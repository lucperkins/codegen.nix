{
  description = "A codegen.nix buf example: a TODO service in Go, Python, and Rust, plus a TypeScript web frontend, all from one Protobuf schema";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Just the buf tool. Outside this repo, use e.g.
    # "https://flakehub.com/f/lucperkins/codegen-buf/0.1", or
    # "https://flakehub.com/f/lucperkins/codegen.nix/0.1" for every tool.
    codegen = {
      url = "path:../../buf";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    # Runs every service together as a process-compose process tree.
    up = {
      url = "github:DeterminateSystems/up";
      inputs.nixpkgs.follows = "nixpkgs";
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
                # Adds `pkgs.lib.mkProcessTree`.
                inputs.up.overlays.default
                # Adds `pkgs.todos`.
                inputs.self.overlays.default
              ];
            };
          }
        );

      # This flake lives in a subdirectory of the codegen.nix repo, so the apps that
      # write to the working tree need to know where it is. Omit at a repo root.
      subdir = "examples/buf";

      app = program: {
        type = "app";
        inherit program;
      };
    in
    {
      # Declaring `schemas` replaces Determinate Nix's defaults, so include the
      # defaults for the outputs this flake has, plus up's `processTrees`.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          apps
          checks
          formatter
          overlays
          packages
          schemas
          ;
        inherit (inputs.up.exportedSchemas) processTrees;
      };

      # Adds `pkgs.todos`: this project's schemas, generated code, and programs.
      overlays.default = final: _prev: {
        todos =
          let
            # buf.yaml (dependency module). In a real project this would often be
            # a flake input, e.g. `src = inputs.googleapis;`, pinned by flake.lock.
            common = final.codegen.buf.module {
              name = "acme-common";
              src = ./common;
            };

            # A buf.yaml dependency on the Buf Schema Registry, plus its buf.lock
            # pin. To update it, set `hash = final.lib.fakeHash;`, change
            # `commit`, build, and copy the hash from the error.
            googleapis = final.codegen.buf.fetchBsr {
              module = "buf.build/googleapis/googleapis";
              commit = "8ac61b9e502343289c8c42b17aa5b245";
              hash = "sha256-cZ9d9pqFhfuaDB1NszBcr5HEKNGy0fp/B/VLz9B03Sw=";
            };

            # buf.yaml (this module)
            todo = final.codegen.buf.module {
              name = "acme-todo";
              src = ./proto;
              deps = [
                common
                googleapis
              ];
              lint.use = [ "STANDARD" ];
              breaking.use = [ "FILE" ];
            };

            # buf.gen.yaml. Each language's generated code lives next to the code
            # that uses it. `includeImports` also generates the dependencies the
            # schema imports (`acme-common` and `google/type/date.proto`), which
            # the services need in order to compile.
            generated = final.codegen.buf.generate {
              module = todo;
              managed = {
                enabled = true;
                override = [
                  {
                    fileOption = "go_package_prefix";
                    value = "example.com/todos/gen";
                  }
                ];
              };
              plugins = with final.codegen.buf.plugins; [
                # Go: messages and Connect handlers.
                (go {
                  out = "services/go/gen";
                  includeImports = true;
                })
                (connectGo {
                  out = "services/go/gen";
                  includeImports = true;
                })

                # Python: protobuf-py messages and connect-python stubs.
                (protobufPy {
                  out = "services/python/gen";
                  includeImports = true;
                })
                (connectPython {
                  out = "services/python/gen";
                  includeImports = true;
                })

                # Rust: buffa messages and connect-rust stubs. Each preset also
                # assembles its output into a mod.rs tree.
                (buffa {
                  out = "services/rust/src/gen/buffa";
                  opt = [
                    "views=true"
                    "json=true"
                  ];
                  includeImports = true;
                })
                (connectRust {
                  out = "services/rust/src/gen/connect";
                  buffaModule = "crate::proto";
                })

                # TypeScript: protobuf-es messages and service descriptors, which
                # connect-es uses directly.
                (es {
                  out = "web/src/gen";
                  includeImports = true;
                })
              ];
            };

            services = {
              todos-go = final.callPackage ./services/go { };
              todos-python = final.callPackage ./services/python { };
              todos-rust = final.callPackage ./services/rust { };
              todos-web = final.callPackage ./web { };
            };
          in
          {
            inherit
              todo
              generated
              services
              ;
          };
      };

      # Every backend plus the web frontend, with readiness probes so the
      # frontend starts once the backends answer. nix run .#processTrees.default
      processTrees = forEachSupportedSystem (
        { pkgs, ... }: {
          default =
            let
              inherit (pkgs.todos) services;
              backend = name: port: {
                description = "TodoService backend on http://127.0.0.1:${toString port}";
                command = pkgs.lib.getExe services.${name};
                environment.PORT = toString port;
                readiness_probe = {
                  exec.command = "curl --fail --silent http://127.0.0.1:${toString port}/";
                  period_seconds = 1;
                  failure_threshold = 30;
                };
              };
            in
            pkgs.lib.mkProcessTree {
              name = "todos";
              packages = [ pkgs.curl ];
              # process-compose's own API server defaults to port 8080, which the
              # web frontend uses.
              environment.PC_PORT_NUM = "8090";
              processes = {
                todos-go = backend "todos-go" 8081;
                todos-python = backend "todos-python" 8082;
                todos-rust = backend "todos-rust" 8083;
                todos-web = {
                  description = "Web frontend on http://127.0.0.1:8080";
                  command = pkgs.lib.getExe services.todos-web;
                  environment.PORT = "8080";
                  depends_on = pkgs.lib.genAttrs [ "todos-go" "todos-python" "todos-rust" ] (_: {
                    condition = "process_healthy";
                  });
                };
              };
            };
        }
      );

      packages = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        p.services
        // {
          # `buf build`
          image = pkgs.codegen.buf.image { module = p.todo; };
          inherit (p) generated;
        }
      );

      apps = forEachSupportedSystem (
        { pkgs, system }:
        let
          p = pkgs.todos;
        in
        {
          # Everything at once: nix run
          default = app (pkgs.lib.getExe inputs.self.processTrees.${system}.default);

          # `buf generate`: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.codegen.buf.syncApp {
                inherit (p) generated;
                inherit subdir;
              }
            )
          );

          # `buf format --write`: nix run .#format
          format = app (
            pkgs.lib.getExe (
              pkgs.codegen.buf.formatApp {
                paths = [
                  "proto"
                  "common"
                ];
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

          lint = pkgs.codegen.buf.lint p.todo;
          format = pkgs.codegen.buf.formatCheck p.todo;
          # In a real project, check against your main branch, e.g.
          # against = pkgs.codegen.buf.module { name = "acme-todo"; src = "${inputs.main}/proto"; };
          breaking = pkgs.codegen.buf.breaking {
            module = p.todo;
            against = p.todo;
          };
          generated = pkgs.codegen.buf.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.services
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
