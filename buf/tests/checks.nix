# Checks for codegen.buf, the Buf flake's `checks`.
{ pkgs }:

let
  inherit (pkgs.codegen) buf;
  inherit (pkgs.testers) testBuildFailure';
  # buf.yaml `deps: [buf.build/bufbuild/protovalidate]` plus its buf.lock pin.
  protovalidate = buf.fetchBsr {
    module = "buf.build/bufbuild/protovalidate";
    commit = "8b6f5f822174457fa6478179e6bb3a88";
    hash = "sha256-huCdLnb3SqZ0qHIYUFVXi9Nyn1pQiiYLgJHHbh2lGBY=";
  };
  # Buf's example check plugin, providing the TIMESTAMP_SUFFIX rule.
  timestampPlugin = pkgs.callPackage ./buf-plugin-timestamp-suffix.nix { };
  timestampModule =
    args:
    buf.module (
      {
        name = "timestamp";
        src = ./timestamp;
      }
      // args
    );
  breakingBefore = buf.module {
    name = "thing";
    src = ./breaking/before;
  };
  generateMain = buf.module {
    name = "main";
    src = ./generate/main;
    deps = [
      (buf.module {
        name = "dep";
        src = ./generate/dep;
      })
    ];
  };
  generated = buf.generate {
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
  # Every preset in `buf.plugins`, in one generate call.
  presets = buf.generate {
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
      (buf.plugins.go { out = "go"; })
      (buf.plugins.connectGo { out = "go"; })
      (buf.plugins.goGrpc { out = "go"; })
      (buf.plugins.python { out = "python"; })
      (buf.plugins.pyi { out = "python"; })
      (buf.plugins.protobufPy { out = "protobuf-py"; })
      (buf.plugins.connectPython { out = "protobuf-py"; })
      (buf.plugins.buffa {
        out = "rust/buffa";
        opt = [ "views=true" ];
      })
      (buf.plugins.connectRust {
        out = "rust/connect";
        buffaModule = "crate::proto";
      })
      (buf.plugins.es { out = "es"; })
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
  image-builds = buf.image { module = generateMain; };

  bsr-dependency = buf.lint (
    buf.module {
      name = "bsr";
      src = ./bsr;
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

  lint-detects-violations = testBuildFailure' {
    drv = buf.lint (
      buf.module {
        name = "lint-bad";
        src = ./lint-bad;
        lint.use = [ "STANDARD" ];
      }
    );
    expectedBuilderExitCode = 100; # Buf found violations
    expectedBuilderLogEntries = [ "should be PascalCase" ];
  };

  generate-rejects-overlapping-plugins = testBuildFailure' {
    drv = buf.generate {
      module = generateMain;
      plugins = [
        (buf.plugins.python { out = "gen"; })
        (buf.plugins.python {
          out = "gen";
          opt = [ "pyi_out" ];
        })
      ];
    };
    expectedBuilderLogEntries = [ "more than one plugin wrote gen/main/v1/main_pb2.py" ];
  };

  # Paths in `ignore`, `ignoreOnly`, and `excludes` are relative to `src`.
  lint-ignore-paths = buf.lint (
    buf.module {
      name = "lint-bad";
      src = ./lint-bad;
      lint = {
        use = [ "STANDARD" ];
        ignore = [ "acme/v1/bad.proto" ];
      };
    }
  );
  lint-ignore-only-paths = buf.lint (
    buf.module {
      name = "lint-bad";
      src = ./lint-bad;
      lint = {
        use = [ "STANDARD" ];
        ignoreOnly = {
          MESSAGE_PASCAL_CASE = [ "acme" ];
          FIELD_LOWER_SNAKE_CASE = [ "acme" ];
        };
      };
    }
  );
  excludes-paths = buf.image {
    module = buf.module {
      name = "generate-main";
      src = ./generate;
      excludes = [ "main" ];
    };
  };

  # `includes` limits the module, and `bsrName` names it in the image.
  includes-and-bsr-name =
    let
      image = buf.image {
        format = "json";
        module = buf.module {
          name = "generate";
          src = ./generate;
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
  check-plugin-detects-violations = testBuildFailure' {
    drv = buf.lint (timestampModule {
      lint.use = [ "TIMESTAMP_SUFFIX" ];
      plugins = [ { package = timestampPlugin; } ];
    });
    expectedBuilderExitCode = 100; # Buf found violations
    expectedBuilderLogEntries = [ ''must end in "_time"'' ];
  };
  check-plugin-options = buf.lint (timestampModule {
    lint.use = [ "TIMESTAMP_SUFFIX" ];
    plugins = [
      {
        package = timestampPlugin;
        options.timestamp_suffix = "_at";
      }
    ];
  });

  # Policies apply their own rules, minus their `ignore` paths.
  policy-detects-violations = testBuildFailure' {
    drv = buf.lint (timestampModule {
      policies = [
        {
          lint.use = [ "TIMESTAMP_SUFFIX" ];
          plugins = [ { package = timestampPlugin; } ];
        }
      ];
    });
    expectedBuilderExitCode = 100; # Buf found violations
    expectedBuilderLogEntries = [ ''must end in "_time"'' ];
  };
  policy-ignore = buf.lint (timestampModule {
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
      inputsModule = buf.module {
        name = "inputs";
        src = ./inputs;
      };
      generated = buf.generate {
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
            image = buf.image {
              module = buf.module {
                name = "dep";
                src = ./generate/dep;
              };
            };
          }
        ];
        plugins = [
          (buf.plugins.python { out = "python"; })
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
      generated = buf.generate {
        module = buf.module {
          name = "main";
          src = ./generate/main;
          deps = [
            (buf.module {
              name = "dep";
              src = ./generate/dep;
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
        (buf.generate {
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

  breaking-detects-changes = testBuildFailure' {
    drv = buf.breaking {
      module = buf.module {
        name = "thing";
        src = ./breaking/after;
      };
      against = breakingBefore;
    };
    expectedBuilderExitCode = 100; # Buf found violations
    expectedBuilderLogEntries = [ "changed type" ];
  };

  breaking-accepts-image = buf.breaking {
    module = breakingBefore;
    against = buf.image { module = breakingBefore; };
  };
}
