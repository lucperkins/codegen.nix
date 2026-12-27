{
  description = "A codegen.nix OpenAPI example: a TODO server in Go and clients in TypeScript, Python, and Rust, all from one OpenAPI spec";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Just the openapi tool. Outside this repo, use e.g.
    # "https://flakehub.com/f/lucperkins/codegen-openapi/0.1", or
    # "https://flakehub.com/f/lucperkins/codegen.nix/0.1" for every tool.
    codegen = {
      url = "path:../../openapi";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
  };

  outputs =
    inputs:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forEachSupportedSystem =
        f:
        inputs.nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import inputs.nixpkgs {
              inherit system;
              overlays = [
                # Adds `pkgs.codegen`.
                inputs.codegen.overlays.default
                # Adds `pkgs.todos`.
                inputs.self.overlays.default
              ];
            };
          }
        );

      # This flake lives in a subdirectory of the codegen.nix repo, so the app
      # that writes to the working tree needs to know where it is. Omit at a
      # repo root.
      subdir = "examples/openapi";

      app = program: {
        type = "app";
        inherit program;
      };
    in
    {
      # Declaring `schemas` replaces Determinate Nix's defaults, so include the
      # defaults for the outputs this flake has.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          apps
          checks
          formatter
          overlays
          packages
          schemas
          ;
      };

      # Adds `pkgs.todos`: this project's schemas, generated code, and programs.
      overlays.default = final: _prev: {
        todos =
          let
            inherit (final.codegen) openapi;

            # api/openapi.yaml plus the schemas it references with relative
            # `$ref`s.
            api = openapi.spec {
              name = "todo";
              src = ./api;
            };

            # In place of oapi-codegen.yaml, the openapi-generator config and
            # .openapi-generator-ignore, and the openapi-python-client config.
            # Each generator runs on the bundled spec, and its output is
            # committed next to the code that uses it.
            generated = openapi.generate {
              spec = api;
              generators = with openapi.plugins; [
                # Go: models, a net/http server interface, and the strict
                # wrapper that turns it into typed request and response objects.
                (oapiCodegen {
                  package = "api";
                  out = "server/api";
                  generate = {
                    models = true;
                    stdHttpServer = true;
                    strictServer = true;
                  };
                })

                # TypeScript: path and schema types for openapi-fetch.
                (openapiTypescript { out = "clients/typescript/src/api"; })

                # Python: an httpx-based client package, without packaging
                # metadata, since clients/python is the project.
                (pythonClient {
                  out = "clients/python/todo_client";
                  meta = "none";
                  config.projectNameOverride = "todo-client";
                })

                # Rust: a blocking reqwest client crate, over plain HTTP. `ignore`
                # replaces .openapi-generator-ignore and leaves out the
                # boilerplate that a crate inside this repo doesn't need.
                (openapiGenerator {
                  generator = "rust";
                  out = "clients/rust/todo-client";
                  additionalProperties = {
                    packageName = "todo-client";
                    supportAsync = false;
                    reqwestDefaultFeatures = "";
                  };
                  ignore = [
                    "git_push.sh"
                    ".travis.yml"
                    ".gitignore"
                    "README.md"
                    "docs/**"
                  ];
                })
              ];
            };

            # .spectral.yaml, for vacuum. This extends vacuum's recommended
            # rules, turns one off, and adds one of this project's own.
            lint = openapi.lint {
              spec = api;
              ruleset = {
                extends = [
                  [
                    "vacuum:oas"
                    "recommended"
                  ]
                ];
                rules = {
                  # Examples would mostly repeat the schemas in a spec this small.
                  oas3-missing-example = "off";
                  acme-operation-id-casing = {
                    description = "operationIds are camelCase, so generated function names read well in every language.";
                    given = "$.paths[*][*].operationId";
                    severity = "error";
                    "then" = {
                      function = "casing";
                      functionOptions.type = "camel";
                    };
                  };
                };
              };
              # Warnings fail the check too.
              failSeverity = "warn";
            };

            # In a real project, compare with your main branch instead, e.g.
            # against = openapi.spec { name = "todo"; src = "${inputs.main}/api"; };
            # where `inputs.main.url = "github:acme/todos/main";` (with `flake = false`).
            against = api;

            services = {
              todos-server = final.callPackage ./server { };
              todos-typescript = final.callPackage ./clients/typescript { };
              todos-python = final.callPackage ./clients/python { };
              todos-rust = final.callPackage ./clients/rust { };
            };

            # Starts the server on a free port inside the build sandbox, runs
            # each client against it, and checks what each one printed.
            integration =
              final.runCommand "todos-integration"
                {
                  nativeBuildInputs = [ final.curl ] ++ builtins.attrValues services;
                  # Lets the macOS sandbox use localhost.
                  __darwinAllowLocalNetworking = true;
                }
                ''
                  PORT=0 todos-server 2> server.log &
                  server=$!
                  trap 'kill "$server"' EXIT
                  url=
                  for _ in $(seq 100); do
                    url="$(sed -n 's|.*listening on \(http://.*\)|\1|p' server.log)"
                    if [ -n "$url" ] && curl --fail --silent "$url/todos" > /dev/null; then
                      break
                    fi
                    url=
                    sleep 0.1
                  done
                  if [ -z "$url" ]; then
                    echo "todos-server didn't start:" >&2
                    cat server.log >&2
                    exit 1
                  fi
                  export TODOS_URL="$url"
                  # stdenv points this at a file that doesn't exist, and httpx
                  # loads it even for plain HTTP.
                  unset SSL_CERT_FILE
                  ${final.lib.concatMapStrings
                    (
                      { client, language }:
                      ''
                        echo "--- ${client}"
                        ${client} | tee ${client}.log
                        grep -qx '  \[x\] Try the ${language} client (high, due 2027-01-15)' ${client}.log
                        grep -qx 'listed 1 todo(s)' ${client}.log
                        grep -q '^deleting again: 404 no todo with id ' ${client}.log
                      ''
                    )
                    [
                      {
                        client = "todos-typescript";
                        language = "TypeScript";
                      }
                      {
                        client = "todos-python";
                        language = "Python";
                      }
                      {
                        client = "todos-rust";
                        language = "Rust";
                      }
                    ]
                  }
                  touch "$out"
                '';
          in
          {
            inherit
              api
              generated
              lint
              against
              services
              integration
              ;
          };
      };

      packages = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        p.services
        // {
          inherit (p) generated;
          # `vacuum bundle --composed`: the spec as one file, as the
          # generators see it.
          bundle = pkgs.codegen.openapi.bundle { spec = p.api; };
          # `oasdiff changelog`: what changed since `against`, as Markdown.
          changelog = pkgs.codegen.openapi.changelog {
            spec = p.api;
            inherit (p) against;
          };
        }
      );

      apps = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        {
          # The server: nix run
          default = app (pkgs.lib.getExe p.services.todos-server);

          # Code generation: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.codegen.openapi.syncApp {
                inherit (p) generated;
                inherit subdir;
              }
            )
          );
        }
        // pkgs.lib.mapAttrs (_: drv: app (pkgs.lib.getExe drv)) p.services
      );

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        {
          # Nix files are formatted with nixfmt (`nix fmt` fixes them).
          nix-format =
            pkgs.runCommand "nix-format"
              {
                src = pkgs.lib.sources.sourceFilesBySuffices ./. [ ".nix" ];
                nativeBuildInputs = [ pkgs.nixfmt ];
              }
              ''
                find "$src" -name '*.nix' -print0 | xargs -0 nixfmt --check
                touch "$out"
              '';

          # `openapi-generator-cli validate`
          validate = pkgs.codegen.openapi.validate p.api;
          # `vacuum lint` with the ruleset above
          inherit (p) lint integration;
          # `oasdiff breaking`
          breaking = pkgs.codegen.openapi.breaking {
            spec = p.api;
            inherit (p) against;
          };
          generated = pkgs.codegen.openapi.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.services
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
