# Checks for codegen.smithy, the smithy flake's `checks`.
{ pkgs }:

let
  inherit (pkgs) lib;
  inherit (pkgs.codegen) smithy;
  inherit (pkgs.testers) testBuildFailure';

  common = smithy.model {
    name = "common";
    src = ./common;
  };
  todoWith =
    src:
    smithy.model {
      name = "todo";
      inherit src;
      deps = [
        common
        smithy.libraries.traits
      ];
    };
  todo = todoWith ./todo;
  todoBreaking = todoWith ./todo-breaking;

  service = "acme.todo#Todos";
  generated = smithy.generate {
    model = todo;
    plugins = [
      (smithy.plugins.openapi {
        inherit service;
        out = "openapi";
      })
      (smithy.plugins.typescriptClient {
        inherit service;
        out = "ts-client";
        package = "@acme/todos";
      })
      (smithy.plugins.typescriptServer {
        inherit service;
        out = "ts-server";
        package = "@acme/todos-server";
        path = "src";
      })
      (smithy.plugins.rustClient {
        inherit service;
        out = "rust-client";
        module = "todo-client";
      })
      (smithy.plugins.rustServer {
        inherit service;
        out = "rust-server";
        module = "todo-server";
      })
      (smithy.plugins.java {
        inherit service;
        out = "java";
        namespace = "com.acme.todo";
        modes = [
          "client"
          "server"
        ];
        path = "java";
      })
    ];
  };

  validators = [ { name = "CamelCase"; } ];
in
{
  # Every preset runs on a model with a dependency, and each preset's options
  # reach its generator.
  plugin-presets =
    pkgs.runCommand "smithy-plugin-presets"
      {
        nativeBuildInputs = [ pkgs.jq ];
      }
      ''
        cd ${generated}
        for f in \
          openapi/Todos.openapi.json \
          ts-client/package.json ts-client/src/TodosClient.ts \
          ts-server/index.ts \
          rust-client/Cargo.toml rust-client/src/client.rs \
          rust-server/Cargo.toml rust-server/src/service.rs \
          java/com/acme/todo/client/TodosClient.java \
          java/com/acme/todo/service/Todos.java
        do
          test -f "$f" || { echo "missing: $f" >&2; find java ts-server >&2; exit 1; }
        done
        jq -e '.openapi == "3.1.0" and .paths["/todos"].post.operationId == "CreateTodo"' openapi/Todos.openapi.json
        jq -e '.components.schemas.Priority.enum == ["low", "high"]' openapi/Todos.openapi.json
        jq -e '.name == "@acme/todos"' ts-client/package.json
        test ! -e ts-server/package.json
        grep -q '^name = "todo-client"' rust-client/Cargo.toml
        grep -q '^name = "todo-server"' rust-server/Cargo.toml
        touch "$out"
      '';

  # `transforms` change the model before the plugins see it.
  transforms =
    let
      public = smithy.generate {
        model = todo;
        transforms = [
          {
            name = "excludeShapesByTag";
            args.tags = [ "internal" ];
          }
        ];
        plugins = [
          (smithy.plugins.openapi {
            inherit service;
            out = "openapi";
          })
        ];
      };
    in
    pkgs.runCommand "smithy-transforms" { nativeBuildInputs = [ pkgs.jq ]; } ''
      jq -e '.paths | has("/purge")' ${generated}/openapi/Todos.openapi.json
      jq -e '.paths | keys == ["/todos"]' ${public}/openapi/Todos.openapi.json
      touch "$out"
    '';

  # A raw plugin spec, with one of the CLI's own plugins.
  raw-plugin =
    let
      raw = smithy.generate {
        model = todo;
        plugins = [
          {
            out = "ast";
            plugin = "model";
          }
        ];
      };
    in
    pkgs.runCommand "smithy-raw-plugin" { } ''
      grep -q 'acme.todo#Todos' ${raw}/ast/model.json
      touch "$out"
    '';

  ast = pkgs.runCommand "smithy-ast" { nativeBuildInputs = [ pkgs.jq ]; } ''
    jq -e '.shapes["acme.todo#Todos"].type == "service"' ${smithy.ast todo}
    jq -e '.shapes["acme.common#Priority"].type == "enum"' ${smithy.ast todo}
    touch "$out"
  '';

  validate = smithy.validate todo;
  validate-detects-errors = testBuildFailure' {
    drv = smithy.validate ./invalid;
    expectedBuilderLogEntries = [ "acme.invalid#Missing" ];
  };

  format = smithy.format todo;
  format-detects-changes = testBuildFailure' {
    drv = smithy.format ./unformatted;
    expectedBuilderLogEntries = [ "would be reformatted" ];
  };

  lint = smithy.lint {
    model = todo;
    inherit validators;
  };
  # A single-file model works too.
  lint-detects-violations = testBuildFailure' {
    drv = smithy.lint {
      model = ./lint-bad.smithy;
      inherit validators;
    };
    expectedBuilderLogEntries = [ "CamelCase" ];
  };
  lint-suppressions = smithy.lint {
    model = ./lint-bad.smithy;
    inherit validators;
    suppressions = [
      {
        id = "CamelCase";
        namespace = "acme.lint";
      }
    ];
  };
  # A warning passes with a higher `failSeverity`, unless it's overridden.
  lint-fail-severity = smithy.lint {
    model = ./lint-bad.smithy;
    inherit validators;
    failSeverity = "ERROR";
  };
  lint-severity-overrides = testBuildFailure' {
    drv = smithy.lint {
      model = ./lint-bad.smithy;
      inherit validators;
      failSeverity = "DANGER";
      severityOverrides = [
        {
          id = "CamelCase";
          namespace = "*";
          severity = "DANGER";
        }
      ];
    };
    expectedBuilderLogEntries = [ "CamelCase" ];
  };

  breaking = smithy.breaking {
    model = todo;
    against = todo;
  };
  breaking-detects-changes = testBuildFailure' {
    drv = smithy.breaking {
      model = todoBreaking;
      against = todo;
    };
    expectedBuilderLogEntries = [ "ChangedMemberTarget" ];
  };
  breaking-fail-severity = testBuildFailure' {
    drv = smithy.breaking {
      model = todoBreaking;
      against = todo;
      failSeverity = "ERROR";
    };
    expectedBuilderLogEntries = [ "ChangedMemberTarget" ];
  };

  # The lock app needs the network, so this only builds it.
  lock-app = smithy.lockApp { inherit (smithy.libraries.traits) dependencies; };

  # When libraries overlap, the class path has the newest version of each jar.
  class-path =
    let
      inherit (import ../lib/maven.nix { inherit pkgs lib; }) jarsOf;
      jars = jarsOf [
        smithy.libraries.typescript
        smithy.libraries.traits
      ];
    in
    assert lib.any (lib.hasSuffix "smithy-aws-traits-1.75.0.jar") jars;
    assert !lib.any (lib.hasSuffix "smithy-aws-traits-1.74.1.jar") jars;
    pkgs.runCommand "smithy-class-path" { } "touch $out";

  generate-rejects-overlapping-plugins = testBuildFailure' {
    drv = smithy.generate {
      model = todo;
      plugins = [
        (smithy.plugins.openapi {
          inherit service;
          out = "openapi";
        })
        (smithy.plugins.openapi {
          inherit service;
          out = "openapi";
          version = "3.0.2";
        })
      ];
    };
    expectedBuilderLogEntries = [ "more than one plugin wrote openapi/Todos.openapi.json" ];
  };
}
