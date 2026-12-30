# Checks for codegen.graphql, the graphql flake's `checks`.
{ pkgs }:

let
  inherit (pkgs.codegen) graphql;
  inherit (pkgs.testers) testBuildFailure';
  schema = graphql.schema {
    name = "todo";
    src = ./schema;
  };
  operations = graphql.documents {
    name = "todo";
    src = ./operations;
  };
  version =
    src:
    graphql.schema {
      name = "todo";
      inherit src;
    };

  generated = graphql.generate {
    inherit schema;
    documents = operations;
    generators = [
      (graphql.plugins.graphqlCodegen {
        out = "ts";
        generates = {
          "client/" = {
            preset = "client";
          };
          "resolvers.ts" = {
            plugins = [
              "typescript"
              "typescript-resolvers"
            ];
            config.useIndexSignature = true;
          };
          "schema.graphql".plugins = [ "schema-ast" ];
        };
        config.enumsAsTypes = true;
      })
      (graphql.plugins.genqlient {
        out = "go";
        package = "todo";
      })
      (graphql.plugins.ariadneCodegen {
        out = "python";
        package = "todo_client";
      })
      (graphql.plugins.rustGraphqlClient {
        out = "rust";
        responseDerives = [ "Debug" ];
      })
    ];
  };
in
{
  # Every preset runs, and none of them writes store paths into the code.
  plugin-presets = pkgs.runCommand "graphql-plugin-presets" { } ''
    cd ${generated}
    for f in \
      ts/client/graphql.ts ts/client/gql.ts ts/resolvers.ts ts/schema.graphql \
      go/generated.go \
      python/todo_client/client.py python/todo_client/list_todos.py \
      rust/todos.rs
    do
      test -f "$f" || { echo "missing: $f" >&2; exit 1; }
    done
    grep -q 'export type ListTodosQuery' ts/client/graphql.ts
    grep -q 'export type Priority' ts/resolvers.ts
    grep -q 'func ListTodos(' go/generated.go
    grep -q 'class ListTodos(BaseModel)' python/todo_client/list_todos.py
    grep -q 'derive(Debug' rust/todos.rs
    if grep -rq '/nix/store\|/build' .; then
      grep -rl '/nix/store\|/build' . >&2
      exit 1
    fi
    touch "$out"
  '';

  # graphql-codegen can generate from a schema alone.
  generate-without-documents = graphql.generate {
    inherit schema;
    generators = [
      (graphql.plugins.graphqlCodegen {
        out = "ts";
        generates."types.ts".plugins = [ "typescript" ];
      })
    ];
  };

  # Client generators throw at evaluation without `documents`.
  generate-requires-documents =
    let
      generated = graphql.generate {
        inherit schema;
        generators = [
          (graphql.plugins.genqlient {
            out = "go";
            package = "todo";
          })
        ];
      };
    in
    assert !(builtins.tryEval generated.drvPath).success;
    pkgs.emptyFile;

  generate-rejects-overlapping-plugins = testBuildFailure' {
    drv = graphql.generate {
      inherit schema;
      generators = [
        (graphql.plugins.graphqlCodegen {
          out = "gen";
          generates."types.ts".plugins = [ "typescript" ];
        })
        (graphql.plugins.graphqlCodegen {
          out = "gen";
          generates."types.ts".plugins = [ "typescript" ];
          config.enumsAsTypes = true;
        })
      ];
    };
    expectedBuilderLogEntries = [ "more than one plugin wrote gen/types.ts" ];
  };

  # The schema's files are combined.
  check = graphql.check schema;
  check-detects-errors = testBuildFailure' {
    drv = graphql.check ./bad-schema;
    expectedBuilderLogEntries = [ "Unknown type \"Missing\"" ];
  };

  introspect = pkgs.runCommand "graphql-introspect" { nativeBuildInputs = [ pkgs.jq ]; } ''
    jq -e '.__schema.types | map(.name) | index("Todo") and index("User")' \
      ${graphql.introspect { inherit schema; }}
    grep -q '^type Todo' ${
      graphql.introspect {
        inherit schema;
        format = "graphql";
      }
    }
    touch "$out"
  '';

  validate = graphql.validate {
    inherit schema;
    documents = operations;
    maxDepth = 5;
  };
  validate-detects-errors = testBuildFailure' {
    drv = graphql.validate {
      inherit schema;
      documents = ./bad-operations;
    };
    expectedBuilderLogEntries = [ "Cannot query field nope on type Todo" ];
  };
  validate-max-depth = testBuildFailure' {
    drv = graphql.validate {
      inherit schema;
      documents = operations;
      maxDepth = 1;
    };
    expectedBuilderLogEntries = [ "exceeds maximum depth of 1" ];
  };

  breaking-accepts-compatible = graphql.breaking {
    schema = version ./schema-compatible;
    against = schema;
  };
  breaking-detects-changes = testBuildFailure' {
    drv = graphql.breaking {
      schema = version ./schema-breaking;
      against = schema;
    };
    expectedBuilderLogEntries = [ "Field done was removed from object type Todo" ];
  };

  diff =
    let
      markdown = graphql.diff {
        schema = version ./schema-breaking;
        against = schema;
      };
      json = graphql.diff {
        schema = version ./schema-compatible;
        against = schema;
        format = "json";
      };
    in
    pkgs.runCommand "graphql-diff" { nativeBuildInputs = [ pkgs.jq ]; } ''
      grep -q '^## Breaking changes' ${markdown}
      grep -q "Field 'done' was removed from object type 'Todo'" ${markdown}
      jq -e 'length == 1 and .[0].level == "NON_BREAKING" and .[0].path == "Todo.notes"' ${json}
      touch "$out"
    '';
}
