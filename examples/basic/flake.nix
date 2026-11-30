{
  description = "A nuf example: a TODO service in Go, Python, and Rust, plus a TypeScript web frontend, all from one Protobuf schema";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Outside this repo, use e.g. "github:lucperkins/nuf".
    nuf = {
      url = "path:../..";
      inputs.nixpkgs.follows = "nixpkgs";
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
                # Adds `pkgs.nuf`.
                inputs.nuf.overlays.default
                # Adds `pkgs.lib.mkProcessTree`.
                inputs.up.overlays.default
              ];
            };
          }
        );

      # This flake lives in a subdirectory of the nuf repo, so the apps that
      # write to the working tree need to know where it is. Omit at a repo root.
      subdir = "examples/basic";

      project =
        pkgs:
        let
          # buf.yaml (dependency module). In a real project this would often be
          # a flake input, e.g. `src = inputs.googleapis;`, pinned by flake.lock.
          common = pkgs.nuf.module {
            name = "acme-common";
            src = ./common;
            # Where `nix run .#push` pushes it. Replace with your own BSR
            # organization.
            bsrName = "buf.build/acme/common";
          };

          # A buf.yaml dependency on the Buf Schema Registry, plus its buf.lock
          # pin. To update it, set `hash = pkgs.lib.fakeHash;`, change
          # `commit`, build, and copy the hash from the error.
          googleapis = pkgs.nuf.fetchBsr {
            module = "buf.build/googleapis/googleapis";
            commit = "8ac61b9e502343289c8c42b17aa5b245";
            hash = "sha256-cZ9d9pqFhfuaDB1NszBcr5HEKNGy0fp/B/VLz9B03Sw=";
          };

          # buf.yaml (this module)
          todo = pkgs.nuf.module {
            name = "acme-todo";
            src = ./proto;
            bsrName = "buf.build/acme/todo";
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
          generated = pkgs.nuf.generate {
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
            plugins = with pkgs.nuf.plugins; [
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
            todos-go = pkgs.callPackage ./services/go { };
            todos-python = pkgs.callPackage ./services/python { };
            todos-rust = pkgs.callPackage ./services/rust { };
            todos-web = pkgs.callPackage ./web { };
          };
        in
        {
          inherit
            todo
            generated
            services
            ;
        };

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
          packages
          schemas
          ;
        inherit (inputs.up.exportedSchemas) processTrees;
      };

      # Every backend plus the web frontend, with readiness probes so the
      # frontend starts once the backends answer. nix run .#processTrees.default
      processTrees = forEachSupportedSystem (
        { pkgs, ... }: {
          default =
            let
              inherit (project pkgs) services;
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
          p = project pkgs;
        in
        p.services
        // {
          # `buf build`
          image = pkgs.nuf.image { module = p.todo; };
          inherit (p) generated;
        }
      );

      apps = forEachSupportedSystem (
        { pkgs, system }:
        let
          p = project pkgs;
        in
        {
          # Everything at once: nix run
          default = app (pkgs.lib.getExe inputs.self.processTrees.${system}.default);

          # `buf push`: nix run .#push (or `nix run .#push -- --dry-run` to
          # check without pushing). Also pushes acme-common, which acme-todo
          # depends on; googleapis is a BSR dependency, so it's referenced.
          push = app (
            pkgs.lib.getExe (
              pkgs.nuf.pushApp {
                module = p.todo;
                create = true;
              }
            )
          );

          # `buf generate`: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.nuf.syncApp {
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
          p = project pkgs;
        in
        {
          lint = pkgs.nuf.lint p.todo;
          format = pkgs.nuf.formatCheck p.todo;
          # In a real project, check against your main branch, e.g.
          # against = pkgs.nuf.module { name = "acme-todo"; src = "${inputs.main}/proto"; };
          breaking = pkgs.nuf.breaking {
            module = p.todo;
            against = p.todo;
          };
          generated = pkgs.nuf.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.services
      );

      # `buf format --write`: nix fmt
      formatter = forEachSupportedSystem (
        { pkgs, ... }:
        pkgs.nuf.formatApp {
          paths = [
            "proto"
            "common"
          ];
          inherit subdir;
        }
      );
    };
}
