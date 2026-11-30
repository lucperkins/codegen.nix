{
  description = "nuf: replace buf.yaml, buf.gen.yaml, and buf.lock with Nix";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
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
              overlays = [ inputs.self.overlays.default ];
            };
          }
        );
    in
    {
      # Declaring `schemas` replaces Determinate Nix's defaults, so include the
      # default schemas for the other outputs this flake has.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          checks
          formatter
          overlays
          schemas
          ;
        lib = {
          version = 1;
          doc = ''
            The `lib` output provides nuf's system-independent Nix functions.

            `lib.mkNuf pkgs` (also available as `pkgs.nuf` via `overlays.default`) returns the nuf API for a given Nixpkgs: `module`, `image`,
            `generate`, `lint`, `breaking`, `formatCheck`, `formatApp`, `syncApp`, and
            `checkGenerated`. Together they replace `buf.yaml`, `buf.gen.yaml`, and `buf.lock`.
          '';
          inventory =
            output:
            let
              descriptions = {
                mkNuf = "Instantiate the nuf API for a Nixpkgs package set";
              };
            in
            {
              children = builtins.mapAttrs (name: value: {
                what = "library function";
                shortDescription = descriptions.${name} or "";
                evalChecks.isFunction = builtins.isFunction value;
              }) output;
            };
        };
      };

      # Usage: nuf = inputs.nuf.lib.mkNuf pkgs;
      lib.mkNuf = pkgs: import ./lib { inherit pkgs; };

      # Adds `pkgs.nuf`, the nuf API for the final package set.
      overlays.default = final: prev: { nuf = inputs.self.lib.mkNuf final; };

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        let
          inherit (pkgs) nuf;
          expectFailure =
            drv: pattern:
            pkgs.runCommand "${drv.name}-fails" { failed = pkgs.testers.testBuildFailure drv; } ''
              grep -q ${pkgs.lib.escapeShellArg pattern} "$failed/testBuildFailure.log"
              touch "$out"
            '';
          # buf.yaml `deps: [buf.build/bufbuild/protovalidate]` plus its buf.lock pin.
          protovalidate = nuf.fetchBsr {
            module = "buf.build/bufbuild/protovalidate";
            commit = "8b6f5f822174457fa6478179e6bb3a88";
            hash = "sha256-huCdLnb3SqZ0qHIYUFVXi9Nyn1pQiiYLgJHHbh2lGBY=";
          };
          breakingBefore = nuf.module {
            name = "thing";
            src = ./tests/breaking/before;
          };
          generateMain = nuf.module {
            name = "main";
            src = ./tests/generate/main;
            deps = [
              (nuf.module {
                name = "dep";
                src = ./tests/generate/dep;
              })
            ];
          };
          generated = nuf.generate {
            module = generateMain;
            managed = {
              enabled = true;
              override = [
                {
                  fileOption = "go_package_prefix";
                  value = "example.com/gen/go";
                }
              ];
            };
            plugins = [
              {
                package = pkgs.protoc-gen-go;
                out = "gen/go";
                opt = [ "paths=source_relative" ];
              }
              {
                protocBuiltin = "python";
                out = "gen/python";
              }
            ];
          };
        in
        {
          image-builds = nuf.image { module = generateMain; };

          bsr-dependency = nuf.lint (
            nuf.module {
              name = "bsr";
              src = ./tests/bsr;
              deps = [ protovalidate ];
              lint.use = [ "STANDARD" ];
            }
          );

          # Only the target module is generated, and managed mode rewrites the
          # Go import path of the dependency.
          generate-with-deps-and-managed-mode = pkgs.runCommand "generate-with-deps-and-managed-mode" { } ''
            test -f ${generated}/gen/go/main/v1/main.pb.go
            test -f ${generated}/gen/python/main/v1/main_pb2.py
            test ! -e ${generated}/gen/go/dep
            grep -q '"example.com/gen/go/dep/v1"' ${generated}/gen/go/main/v1/main.pb.go
            touch "$out"
          '';

          lint-detects-violations = expectFailure (nuf.lint (
            nuf.module {
              name = "lint-bad";
              src = ./tests/lint-bad;
              lint.use = [ "STANDARD" ];
            }
          )) "should be PascalCase";

          breaking-detects-changes = expectFailure (nuf.breaking {
            module = nuf.module {
              name = "thing";
              src = ./tests/breaking/after;
            };
            against = breakingBefore;
          }) "changed type";

          breaking-accepts-image = nuf.breaking {
            module = breakingBefore;
            against = nuf.image { module = breakingBefore; };
          };
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-rfc-style);
    };
}
