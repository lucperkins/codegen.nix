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
          packages
          schemas
          ;
        lib = {
          version = 1;
          doc = ''
            The `lib` output provides nuf's system-independent Nix functions.

            `lib.mkNuf pkgs` (also available as `pkgs.nuf` via `overlays.default`) returns the nuf API for a given Nixpkgs: `module`, `fetchBsr`, `image`,
            `generate`, `plugins` (presets for Go, Python, Rust, and JavaScript), `lint`, `breaking`, `formatCheck`, `formatApp`, `syncApp`, and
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
          # Buf's example check plugin, providing the TIMESTAMP_SUFFIX rule.
          timestampPlugin = pkgs.callPackage ./tests/nix/buf-plugin-timestamp-suffix.nix { };
          timestampModule =
            args:
            nuf.module (
              {
                name = "timestamp";
                src = ./tests/timestamp;
              }
              // args
            );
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
          # Every preset in `nuf.plugins`, in one generate call.
          presets = nuf.generate {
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
            plugins = with nuf.plugins; [
              (go { out = "go"; })
              (connectGo { out = "go"; })
              (goGrpc { out = "go"; })
              (python { out = "python"; })
              (pyi { out = "python"; })
              (protobufPy { out = "protobuf-py"; })
              (connectPython { out = "protobuf-py"; })
              (buffa {
                out = "rust/buffa";
                opt = [ "views=true" ];
              })
              (connectRust {
                out = "rust/connect";
                buffaModule = "crate::proto";
              })
              (es { out = "es"; })
            ];
          };
        in
        {
          # Every preset runs, including the multi-pass Rust ones.
          plugin-presets = pkgs.runCommand "plugin-presets" { } ''
            cd ${presets}
            for f in \
              go/main/v1/main.pb.go \
              go/main/v1/mainv1connect/main.connect.go \
              go/main/v1/main_grpc.pb.go \
              python/main/v1/main_pb2.py \
              python/main/v1/main_pb2.pyi \
              protobuf-py/main/v1/main_pb.py \
              protobuf-py/main/v1/main_connect.py \
              rust/buffa/main.v1.main.rs \
              rust/buffa/main.v1.main.__view.rs \
              rust/buffa/mod.rs \
              rust/connect/main.v1.main.__connect.rs \
              rust/connect/mod.rs \
              es/main/v1/main_pb.ts
            do
              test -f "$f" || { echo "missing: $f" >&2; exit 1; }
            done
            grep -q 'export const MainService' es/main/v1/main_pb.ts
            touch "$out"
          '';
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

          generate-rejects-overlapping-plugins = expectFailure (nuf.generate {
            module = generateMain;
            plugins = [
              (nuf.plugins.python { out = "gen"; })
              (nuf.plugins.python {
                out = "gen";
                opt = [ "pyi_out" ];
              })
            ];
          }) "more than one plugin wrote gen/main/v1/main_pb2.py";

          # Paths in `ignore`, `ignoreOnly`, and `excludes` are relative to `src`.
          lint-ignore-paths = nuf.lint (
            nuf.module {
              name = "lint-bad";
              src = ./tests/lint-bad;
              lint = {
                use = [ "STANDARD" ];
                ignore = [ "acme/v1/bad.proto" ];
              };
            }
          );
          lint-ignore-only-paths = nuf.lint (
            nuf.module {
              name = "lint-bad";
              src = ./tests/lint-bad;
              lint = {
                use = [ "STANDARD" ];
                ignoreOnly = {
                  MESSAGE_PASCAL_CASE = [ "acme" ];
                  FIELD_LOWER_SNAKE_CASE = [ "acme" ];
                };
              };
            }
          );
          excludes-paths = nuf.image {
            module = nuf.module {
              name = "generate-main";
              src = ./tests/generate;
              excludes = [ "main" ];
            };
          };

          # `includes` limits the module, and `bsrName` names it in the image.
          includes-and-bsr-name =
            let
              image = nuf.image {
                format = "json";
                module = nuf.module {
                  name = "generate";
                  src = ./tests/generate;
                  includes = [ "dep" ];
                  bsrName = "buf.build/acme/dep";
                };
              };
            in
            pkgs.runCommand "includes-and-bsr-name" { nativeBuildInputs = [ pkgs.jq ]; } ''
              jq -e '[.file[].name] == ["dep/dep/v1/dep.proto"]' ${image}
              jq -e '.file[0].bufExtension.moduleInfo.name.repository == "dep"' ${image}
              touch "$out"
            '';

          # Check plugins add rules, configured with their options.
          check-plugin-detects-violations = expectFailure (nuf.lint (timestampModule {
            lint.use = [ "TIMESTAMP_SUFFIX" ];
            plugins = [ { package = timestampPlugin; } ];
          })) ''must end in "_time"'';
          check-plugin-options = nuf.lint (timestampModule {
            lint.use = [ "TIMESTAMP_SUFFIX" ];
            plugins = [
              {
                package = timestampPlugin;
                options.timestamp_suffix = "_at";
              }
            ];
          });

          # Policies apply their own rules, minus their `ignore` paths.
          policy-detects-violations = expectFailure (nuf.lint (timestampModule {
            policies = [
              {
                lint.use = [ "TIMESTAMP_SUFFIX" ];
                plugins = [ { package = timestampPlugin; } ];
              }
            ];
          })) ''must end in "_time"'';
          policy-ignore = nuf.lint (timestampModule {
            policies = [
              {
                lint.use = [ "TIMESTAMP_SUFFIX" ];
                plugins = [ { package = timestampPlugin; } ];
                ignore = [ "acme/event" ];
              }
            ];
          });

          # Every kind of input and filter, plus a plugin binary with arguments.
          generate-inputs =
            let
              inputsModule = nuf.module {
                name = "inputs";
                src = ./tests/inputs;
              };
              generated = nuf.generate {
                inputs = [
                  {
                    module = inputsModule;
                    excludePaths = [ "b" ];
                  }
                  {
                    module = inputsModule;
                    paths = [ "b/v1/b.proto" ];
                  }
                  {
                    module = generateMain;
                    protoFile = "main/v1/main.proto";
                  }
                  {
                    image = nuf.image {
                      module = nuf.module {
                        name = "dep";
                        src = ./tests/generate/dep;
                      };
                    };
                  }
                ];
                plugins = [
                  (nuf.plugins.python { out = "python"; })
                  {
                    bin = pkgs.lib.getExe pkgs.bash;
                    args = [
                      "-c"
                      ''exec ${pkgs.lib.getExe pkgs.protoc-gen-es} "$@"''
                      "protoc-gen-es"
                    ];
                    out = "es";
                    opt = [ "target=ts" ];
                  }
                ];
              };
            in
            pkgs.runCommand "generate-inputs" { } ''
              cd ${generated}
              actual=$(find python es -type f | sort | tr '\n' ' ')
              expected="es/a/v1/a_pb.ts es/b/v1/b_pb.ts es/dep/v1/dep_pb.ts es/main/v1/main_pb.ts python/a/v1/a_pb2.py python/b/v1/b_pb2.py python/dep/v1/dep_pb2.py python/main/v1/main_pb2.py "
              if [ "$actual" != "$expected" ]; then
                echo "got: $actual" >&2
                exit 1
              fi
              touch "$out"
            '';

          # Managed mode's `path` rules are relative to `src`, and its `module`
          # rules match `bsrName`.
          generate-managed-rules =
            let
              generated = nuf.generate {
                module = nuf.module {
                  name = "main";
                  src = ./tests/generate/main;
                  deps = [
                    (nuf.module {
                      name = "dep";
                      src = ./tests/generate/dep;
                      bsrName = "buf.build/acme/dep";
                    })
                  ];
                };
                managed = {
                  enabled = true;
                  disable = [ { module = "buf.build/acme/dep"; } ];
                  override = [
                    {
                      fileOption = "java_package_prefix";
                      value = "com.example";
                    }
                    {
                      fileOption = "java_package";
                      path = "main/v1/main.proto";
                      value = "com.specific.main";
                    }
                  ];
                };
                plugins = [
                  {
                    protocBuiltin = "java";
                    out = "java";
                    includeImports = true;
                  }
                ];
              };
            in
            pkgs.runCommand "generate-managed-rules" { } ''
              cd ${generated}/java
              grep -q '^package com.specific.main;' com/specific/main/*.java
              grep -q '^package dep.v1;' dep/v1/*.java
              touch "$out"
            '';

          # Remote plugins are rejected when the flake is evaluated.
          generate-rejects-remote-plugins =
            assert
              !(builtins.tryEval
                (nuf.generate {
                  module = generateMain;
                  plugins = [
                    {
                      remote = "buf.build/protocolbuffers/go";
                      out = "go";
                    }
                  ];
                }).drvPath
              ).success;
            pkgs.runCommand "generate-rejects-remote-plugins" { } "touch $out";

          # `buf push` layout: BSR dependencies become pinned `deps`, local ones
          # are pushed alongside, and every pushed module needs a `bsrName`.
          push-workspace =
            let
              pushable =
                depBsrName:
                nuf.module {
                  name = "main";
                  src = ./tests/generate/main;
                  bsrName = "buf.build/acme/main";
                  deps = [
                    (nuf.module {
                      name = "dep";
                      src = ./tests/generate/dep;
                      bsrName = depBsrName;
                    })
                    protovalidate
                  ];
                };
              ws = nuf.pushWorkspace (pushable "buf.build/acme/dep");
            in
            assert !(builtins.tryEval (nuf.pushWorkspace (pushable null)).drvPath).success;
            pkgs.runCommand "push-workspace"
              {
                nativeBuildInputs = [ pkgs.jq ];
                app = nuf.pushApp {
                  module = pushable "buf.build/acme/dep";
                  labels = [ "main" ];
                  create = true;
                };
              }
              ''
                jq -e '.deps == ["buf.build/bufbuild/protovalidate:8b6f5f822174457fa6478179e6bb3a88"]' ${ws}/buf.yaml
                jq -e '[.modules[].name] == ["buf.build/acme/main", "buf.build/acme/dep"]' ${ws}/buf.yaml
                test ! -e ${ws}/_deps/buf.build_bufbuild_protovalidate
                grep -q -- "--create" "$app/bin/nuf-push"
                touch "$out"
              '';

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

      # protoc plugins that nuf's presets use but Nixpkgs doesn't have.
      packages = forEachSupportedSystem ({ pkgs, ... }: pkgs.nuf.packages);

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
