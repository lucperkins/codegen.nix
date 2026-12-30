# Checks for codegen.flatbuffers, the flatbuffers flake's `checks`.
{ pkgs }:

let
  inherit (pkgs.codegen) flatbuffers;
  inherit (pkgs.testers) testBuildFailure';
  dep = flatbuffers.module {
    name = "dep";
    src = ./dep;
  };
  main = flatbuffers.module {
    name = "main";
    src = ./main;
    deps = [ dep ];
  };
  # One file of another version of `main`.
  version =
    dir:
    flatbuffers.module {
      name = "main";
      src = dir;
      deps = [ dep ];
    };
  presets = flatbuffers.generate {
    module = main;
    plugins = [
      (flatbuffers.plugins.cpp {
        out = "cpp";
        args = [ "--gen-object-api" ];
      })
      (flatbuffers.plugins.go { out = "go"; })
      (flatbuffers.plugins.java { out = "java"; })
      (flatbuffers.plugins.kotlin { out = "kotlin"; })
      (flatbuffers.plugins.python { out = "python"; })
      (flatbuffers.plugins.rust { out = "rust"; })
      (flatbuffers.plugins.swift { out = "swift"; })
      (flatbuffers.plugins.ts { out = "ts"; })
    ];
  };
in
{
  # Every preset runs. Only the module's own files are generated, except by
  # `ts`, which also generates dependencies for its entry points.
  plugin-presets = pkgs.runCommand "flatbuffers-plugin-presets" { } ''
    cd ${presets}
    for f in \
      cpp/todo_generated.h cpp/list_generated.h \
      go/acme/Todo.go go/acme/TodoList.go \
      java/acme/Todo.java kotlin/acme/Todo.kt \
      python/acme/Todo.py \
      rust/todo_generated.rs swift/todo_generated.swift \
      ts/acme/todo.ts ts/acme/todo-list.ts ts/common/priority.ts
    do
      test -f "$f" || { echo "missing: $f" >&2; exit 1; }
    done
    test ! -e go/common
    grep -q 'struct TodoT' cpp/todo_generated.h
    touch "$out"
  '';

  # `jsonschema` needs a `root_type` in every file, so `files` limits the
  # module to the one that has it.
  jsonschema =
    let
      generated = flatbuffers.generate {
        module = flatbuffers.module {
          name = "main";
          src = ./main;
          deps = [ dep ];
          files = [ "acme/todo.fbs" ];
        };
        plugins = [ (flatbuffers.plugins.jsonschema { out = "schema"; }) ];
      };
    in
    pkgs.runCommand "flatbuffers-jsonschema" { nativeBuildInputs = [ pkgs.jq ]; } ''
      jq -e '.definitions.acme_Todo.properties.title.type == "string"' ${generated}/schema/todo.schema.json
      touch "$out"
    '';

  check = flatbuffers.check main;
  check-detects-errors = testBuildFailure' {
    drv = flatbuffers.check (
      flatbuffers.module {
        name = "bad";
        src = ./bad;
      }
    );
    expectedBuilderLogEntries = [ "type referenced but not defined" ];
  };

  # `requireExplicitIds` rejects fields without `(id: N)`.
  require-explicit-ids = testBuildFailure' {
    drv = flatbuffers.check (
      flatbuffers.module {
        name = "main";
        src = ./main;
        deps = [ dep ];
        requireExplicitIds = true;
      }
    );
    expectedBuilderLogEntries = [ "id" ];
  };

  schema = pkgs.runCommand "flatbuffers-schema" { } ''
    test -s ${flatbuffers.schema main}/acme/todo.bfbs
    test -s ${flatbuffers.schema main}/acme/list.bfbs
    touch "$out"
  '';

  breaking-accepts-compatible = flatbuffers.breaking {
    module = version ./compatible;
    against = main;
  };
  breaking-detects-changes = testBuildFailure' {
    drv = flatbuffers.breaking {
      module = version ./incompatible;
      against = main;
    };
    expectedBuilderLogEntries = [ "types differ for field: acme.Todo.title" ];
  };
  breaking-against-schema = testBuildFailure' {
    drv = flatbuffers.breaking {
      module = version ./incompatible;
      against = flatbuffers.schema main;
    };
    expectedBuilderLogEntries = [ "types differ for field: acme.Todo.title" ];
  };

  # JSON to binary and back.
  data-round-trip =
    let
      binary = flatbuffers.toBinary {
        module = main;
        file = "acme/todo.fbs";
        json = ./data/todo.json;
      };
      json = flatbuffers.toJson {
        module = main;
        file = "acme/todo.fbs";
        inherit binary;
      };
    in
    pkgs.runCommand "flatbuffers-data-round-trip" { nativeBuildInputs = [ pkgs.jq ]; } ''
      test "$(head -c 8 ${binary} | tail -c 4)" = TODO
      jq -e '. == {"title": "Write tests", "priority": "High"}' ${json}
      touch "$out"
    '';

  generate-rejects-overlapping-plugins = testBuildFailure' {
    drv = flatbuffers.generate {
      module = main;
      plugins = [
        (flatbuffers.plugins.go { out = "gen"; })
        (flatbuffers.plugins.go {
          out = "gen";
          args = [ "--gen-object-api" ];
        })
      ];
    };
    expectedBuilderLogEntries = [ "more than one plugin wrote gen/acme/" ];
  };
}
