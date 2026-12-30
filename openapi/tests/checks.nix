# Checks for codegen.openapi, the openapi flake's `checks`.
{ pkgs }:

let
  inherit (pkgs.codegen) openapi;
  inherit (pkgs.testers) testBuildFailure';
  todo = openapi.spec {
    name = "todo";
    src = ./todo;
  };
  lintBad = openapi.spec {
    name = "lint-bad";
    src = ./lint-bad;
  };
  generated = openapi.generate {
    spec = todo;
    generators = [
      (openapi.plugins.openapiGenerator {
        generator = "go";
        out = "go-client";
        additionalProperties.packageName = "todo";
        ignore = [
          "git_push.sh"
          ".travis.yml"
          "test/**"
          "docs/**"
        ];
      })
      (openapi.plugins.oapiCodegen {
        package = "todo";
        out = "go-server";
        generate = {
          models = true;
          stdHttpServer = true;
        };
      })
      (openapi.plugins.pythonClient {
        out = "python";
        config.projectNameOverride = "todo-client";
      })
      (openapi.plugins.openapiTypescript { out = "ts"; })
    ];
  };
in
{
  # Every preset runs on the bundled two-file spec, and each preset's
  # options reach its generator.
  plugin-presets = pkgs.runCommand "openapi-plugin-presets" { } ''
    cd ${generated}
    for f in \
      go-client/model_todo.go go-client/api_todos.go \
      go-server/todo.gen.go \
      python/pyproject.toml python/todo_client/models/todo.py \
      ts/schema.d.ts
    do
      test -f "$f" || { echo "missing: $f" >&2; exit 1; }
    done
    grep -q '^package todo' go-client/model_todo.go
    test ! -e go-client/git_push.sh
    test ! -e go-client/docs
    grep -q 'ServerInterface' go-server/todo.gen.go
    grep -q 'type Todo struct' go-server/todo.gen.go
    grep -q '"/todos"' ts/schema.d.ts
    grep -q 'name = "todo-client"' python/pyproject.toml
    if find . -name .ruff_cache | grep -q .; then
      echo "ruff cache left behind" >&2
      exit 1
    fi
    touch "$out"
  '';

  # Composed bundling turns the referenced file into a named component.
  bundle =
    let
      bundled = openapi.bundle {
        spec = todo;
        format = "json";
      };
    in
    pkgs.runCommand "openapi-bundle" { nativeBuildInputs = [ pkgs.jq ]; } ''
      jq -e '.components.schemas.todo.required == ["id", "title"]' ${bundled}
      jq -e '.paths["/todos"].get.responses["200"].content["application/json"].schema.items["$ref"] == "#/components/schemas/todo"' ${bundled}
      touch "$out"
    '';

  # A single-file spec works too.
  single-file = openapi.validate ./single.yaml;

  validate = openapi.validate todo;
  validate-detects-errors = testBuildFailure' {
    drv = openapi.validate (
      openapi.spec {
        name = "invalid";
        src = ./invalid;
      }
    );
    expectedBuilderLogEntries = [ "attribute info is missing" ];
  };

  lint = openapi.lint { spec = todo; };
  lint-detects-violations = testBuildFailure' {
    drv = openapi.lint {
      spec = lintBad;
    };
    expectedBuilderLogEntries = [ "must be defined as part of the path" ];
  };

  # A ruleset written in Nix can extend a built-in ruleset and turn rules
  # off; with the path and info rules off, only the operationId rule fails.
  lint-ruleset = openapi.lint {
    spec = lintBad;
    ruleset = {
      extends = [
        [
          "spectral:oas"
          "recommended"
        ]
      ];
      rules = {
        info-description = "off";
        path-params = "off";
        operation-operationId = "off";
      };
    };
  };
  lint-ruleset-rules = testBuildFailure' {
    drv = openapi.lint {
      spec = lintBad;
      ruleset = {
        extends = [
          [
            "spectral:oas"
            "recommended"
          ]
        ];
        rules = {
          info-description = "off";
          path-params = "off";
        };
      };
    };
    expectedBuilderLogEntries = [ "does not contain an `operationId`" ];
  };

  breaking = openapi.breaking {
    spec = todo;
    against = todo;
  };
  breaking-detects-changes = testBuildFailure' {
    drv = openapi.breaking {
      spec = openapi.spec {
        name = "todo";
        src = ./todo-breaking;
      };
      against = todo;
    };
    expectedBuilderLogEntries = [ "response-property-type-changed" ];
  };

  changelog =
    let
      log = openapi.changelog {
        spec = openapi.spec {
          name = "todo";
          src = ./todo-breaking;
        };
        against = todo;
      };
    in
    pkgs.runCommand "openapi-changelog" { } ''
      grep -q 'changed from `string` to `integer`' ${log}
      touch "$out"
    '';

  generate-rejects-overlapping-generators = testBuildFailure' {
    drv = openapi.generate {
      spec = todo;
      generators = [
        (openapi.plugins.openapiTypescript { out = "ts"; })
        (openapi.plugins.openapiTypescript {
          out = "ts";
          args = [ "--immutable" ];
        })
      ];
    };
    expectedBuilderLogEntries = [ "more than one plugin wrote ts/schema.d.ts" ];
  };
}
