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
    # A plugin that isn't in Nixpkgs, built from source and pinned by flake.lock.
    buffa = {
      url = "github:anthropics/buffa/v0.9.2";
      flake = false;
    };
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
          plugins = import ./nix/plugins.nix {
            inherit pkgs;
            buffaSrc = inputs.buffa;
          };

          # buf.yaml (dependency module). In a real project this would often be
          # a flake input, e.g. `src = inputs.googleapis;`, pinned by flake.lock.
          common = pkgs.nuf.module {
            name = "acme-common";
            src = ./common;
          };

          # buf.yaml (this module)
          todo = pkgs.nuf.module {
            name = "acme-todo";
            src = ./proto;
            deps = [ common ];
            lint.use = [ "STANDARD" ];
            breaking.use = [ "FILE" ];
          };

          # buf.gen.yaml. Each language's generated code lives next to the code
          # that uses it. `includeImports` also generates `acme-common`, which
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
            plugins = [
              # Go: messages and Connect handlers.
              {
                package = pkgs.protoc-gen-go;
                out = "services/go/gen";
                opt = [ "paths=source_relative" ];
                includeImports = true;
              }
              {
                package = pkgs.protoc-gen-connect-go;
                out = "services/go/gen";
                opt = [ "paths=source_relative" ];
                includeImports = true;
              }

              # Python: protobuf-py messages and connect-python stubs.
              {
                package = plugins.protoc-gen-py;
                out = "services/python/gen";
                includeImports = true;
              }
              {
                package = plugins.protoc-gen-connectrpc;
                out = "services/python/gen";
                includeImports = true;
              }

              # Rust: buffa messages and connect-rust stubs, each assembled into
              # a mod.rs tree by protoc-gen-buffa-packaging.
              {
                package = plugins.protoc-gen-buffa;
                out = "services/rust/src/gen/buffa";
                opt = [
                  "views=true"
                  "json=true"
                ];
                includeImports = true;
              }
              {
                package = plugins.protoc-gen-buffa;
                bin = pkgs.lib.getExe' plugins.protoc-gen-buffa "protoc-gen-buffa-packaging";
                out = "services/rust/src/gen/buffa";
                strategy = "all";
                includeImports = true;
              }
              {
                package = plugins.protoc-gen-connect-rust;
                out = "services/rust/src/gen/connect";
                opt = [ "buffa_module=crate::proto" ];
              }
              {
                package = plugins.protoc-gen-buffa;
                bin = pkgs.lib.getExe' plugins.protoc-gen-buffa "protoc-gen-buffa-packaging";
                out = "services/rust/src/gen/connect";
                strategy = "all";
                opt = [ "filter=services" ];
              }

              # TypeScript: protobuf-es messages and service descriptors, which
              # connect-es uses directly.
              {
                package = pkgs.protoc-gen-es;
                out = "web/src/gen";
                opt = [ "target=ts" ];
                includeImports = true;
              }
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
            plugins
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
        p.plugins
        // p.services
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
