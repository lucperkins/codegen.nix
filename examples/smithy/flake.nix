{
  description = "A codegen.nix Smithy example: a TODO server in Rust, clients in Rust and TypeScript, and an OpenAPI spec, all from one Smithy model";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Outside this repo, use
    # "https://flakehub.com/f/lucperkins/codegen-smithy/0.1".
    codegen = {
      url = "path:../../smithy";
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
      subdir = "examples/smithy";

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
            inherit (final.codegen) smithy;

            # Shapes that several services could share.
            common = smithy.model {
              name = "common";
              src = ./model/common;
            };

            api = smithy.model {
              name = "todo";
              src = ./model/todo;
              deps = [
                common
                # aws.protocols#restJson1 and smithy.framework#ValidationException
                smithy.libraries.traits
              ];
            };

            service = "acme.todo#Todos";

            # In place of smithy-build.json. Each plugin's output is committed
            # next to the code that uses it.
            generated = smithy.generate {
              model = api;
              plugins = [
                # Rust: a server crate that routes requests to typed handlers,
                # on hyper 1.
                (smithy.plugins.rustServer {
                  inherit service;
                  out = "server/todo-server-sdk";
                  module = "todo-server-sdk";
                  settings.codegen."http-1x" = true;
                })

                # Rust: a client crate.
                (smithy.plugins.rustClient {
                  inherit service;
                  out = "clients/rust/todo-client";
                  module = "todo-client";
                })

                # TypeScript: a client package.
                (smithy.plugins.typescriptClient {
                  inherit service;
                  out = "clients/typescript/todo-client";
                  package = "@acme/todos";
                })

                # The same API as an OpenAPI spec.
                (smithy.plugins.openapi {
                  inherit service;
                  out = "openapi";
                })
              ];
            };

            # Smithy's linters, which are off by default. These would otherwise
            # be `metadata validators` in a .smithy file.
            lint = smithy.lint {
              model = api;
              validators = [
                { name = "CamelCase"; }
                { name = "RepeatedShapeName"; }
                # One of this project's own.
                {
                  name = "EmitEachSelector";
                  id = "ErrorWithoutMessage";
                  severity = "DANGER";
                  message = "Errors need a message, so that clients have something to show.";
                  configuration.selector = "structure[trait|error]:not(:test(> member[id|member=message]))";
                }
              ];
            };

            # In a real project, compare with your main branch instead, e.g.
            # against = smithy.model { name = "todo"; src = "${inputs.main}/model/todo"; ... };
            # where `inputs.main.url = "github:acme/todos/main";` (with `flake = false`).
            against = api;

            services = {
              todos-server = final.callPackage ./server { };
              todos-typescript = final.callPackage ./clients/typescript { };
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
                  ${final.lib.concatMapStrings
                    (
                      { client, language }:
                      ''
                        echo "--- ${client}"
                        ${client} | tee ${client}.log
                        grep -qx '  \[x\] Try the ${language} client (high, due 2027-01-15)' ${client}.log
                        grep -qx 'listed 1 todo(s)' ${client}.log
                        grep -q '^deleting again: 404 no todo with id ' ${client}.log
                        grep -q '^empty title: ' ${client}.log
                      ''
                    )
                    [
                      {
                        client = "todos-typescript";
                        language = "TypeScript";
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
        { pkgs }:
        let
          p = pkgs.todos;
        in
        p.services
        // {
          inherit (p) generated;
          # `smithy ast`: the whole model as one JSON document.
          ast = pkgs.codegen.smithy.ast p.api;
        }
      );

      apps = forEachSupportedSystem (
        { pkgs }:
        let
          p = pkgs.todos;
        in
        {
          # The server: nix run
          default = app (pkgs.lib.getExe p.services.todos-server);

          # Code generation: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.codegen.smithy.syncApp {
                inherit (p) generated;
                inherit subdir;
              }
            )
          );
        }
        // pkgs.lib.mapAttrs (_: drv: app (pkgs.lib.getExe drv)) p.services
      );

      checks = forEachSupportedSystem (
        { pkgs }:
        let
          p = pkgs.todos;
        in
        {
          # Nix files are formatted with nixfmt (`nix fmt` fixes them).
          nix-format = pkgs.nixfmt-tree.check ./.;

          # `smithy validate`
          validate = pkgs.codegen.smithy.validate p.api;
          # `smithy format --check`
          format = pkgs.codegen.smithy.format p.api;
          # `smithy validate` with the validators above
          inherit (p) lint integration;
          # `smithy diff`
          breaking = pkgs.codegen.smithy.breaking {
            model = p.api;
            inherit (p) against;
          };
          generated = pkgs.codegen.smithy.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.services
      );

      formatter = forEachSupportedSystem ({ pkgs }: pkgs.nixfmt-tree);
    };
}
