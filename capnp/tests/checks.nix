# Checks for codegen.capnp, the capnp flake's `checks`.
{ pkgs }:

let
  inherit (pkgs.codegen) capnp;
  inherit (pkgs.testers) testBuildFailure';
  dep = capnp.module {
    name = "dep";
    src = ./dep;
  };
  # The fixtures carry Go and Java annotations. The Go and Java presets add
  # those schemas' import paths, so `main` only needs `dep`; other uses need
  # the schemas in `deps`.
  main = capnp.module {
    name = "main";
    src = ./main;
    deps = [ dep ];
  };
  mainWithSchemas = capnp.module {
    name = "main";
    src = ./main;
    deps = [
      dep
      capnp.schemas.go
      capnp.schemas.java
    ];
  };
  presets = capnp.generate {
    module = main;
    plugins = [
      (capnp.plugins.cpp { out = "cpp"; })
      (capnp.plugins.rust { out = "rust"; })
      (capnp.plugins.java { out = "java"; })
      (capnp.plugins.go { out = "go"; })
      (capnp.plugins.ts { out = "ts"; })
    ];
  };
in
{
  # Every preset runs, finds its annotation schemas without `deps`, and only
  # generates the module's own files.
  plugin-presets = pkgs.runCommand "capnp-plugin-presets" { } ''
    cd ${presets}
    for f in \
      cpp/acme/todo.capnp.h cpp/acme/todo.capnp.c++ cpp/acme/list.capnp.h \
      rust/acme/todo_capnp.rs rust/acme/list_capnp.rs \
      java/acme/TodoProto.java java/acme/ListProto.java \
      go/acme/todo.capnp.go go/acme/list.capnp.go \
      ts/acme/todo.ts ts/acme/list.ts
    do
      test -f "$f" || { echo "missing: $f" >&2; exit 1; }
    done
    if find . -path '*common*' | grep -q .; then
      echo "dependency was generated" >&2
      exit 1
    fi
    grep -q 'package acme' go/acme/todo.capnp.go
    grep -q 'export class TodoList' ts/acme/list.ts
    touch "$out"
  '';

  # capnpc-js and capnpc-dts typecheck their output, so they need to find the
  # capnp-es runtime, and (since capnp-es mishandles absolute imports) a module
  # whose files don't import other modules' types.
  es-js-dts =
    let
      generated = capnp.generate {
        module = capnp.module {
          name = "dep";
          src = ./dep;
          deps = [
            capnp.schemas.go
            capnp.schemas.java
          ];
        };
        plugins = [
          (capnp.plugins.js { out = "js"; })
          (capnp.plugins.dts { out = "js"; })
        ];
      };
    in
    pkgs.runCommand "capnp-es-js" { } ''
      grep -q 'Priority' ${generated}/js/common/priority.js
      grep -q 'Priority' ${generated}/js/common/priority.d.ts
      touch "$out"
    '';

  # A module that imports annotation schemas checks once they're in `deps`.
  check = capnp.check mainWithSchemas;

  check-detects-errors = testBuildFailure' {
    drv = capnp.check (
      capnp.module {
        name = "bad";
        src = ./bad;
      }
    );
    expectedBuilderLogEntries = [ "Not defined: NoSuchType" ];
  };

  # `files` limits what's compiled and generated.
  files =
    let
      generated = capnp.generate {
        module = capnp.module {
          name = "main";
          src = ./main;
          # The schemas also import java.capnp, which no plugin here provides.
          deps = [
            dep
            capnp.schemas.java
          ];
          files = [ "acme/todo.capnp" ];
        };
        plugins = [ (capnp.plugins.go { out = "go"; }) ];
      };
    in
    pkgs.runCommand "capnp-files" { } ''
      test -f ${generated}/go/acme/todo.capnp.go
      test ! -e ${generated}/go/acme/list.capnp.go
      touch "$out"
    '';

  # A raw plugin gets its `args` and the request on stdin, running in `out`,
  # and `importPaths` reach the compiler.
  raw-plugin =
    let
      plugin = pkgs.writeShellScriptBin "capnpc-test" ''
        echo "$@" > args.txt
        wc -c > size.txt
      '';
      generated = capnp.generate {
        module = capnp.module {
          name = "main";
          src = ./main;
          deps = [
            dep
            capnp.schemas.java
          ];
        };
        plugins = [
          {
            package = plugin;
            out = "raw";
            args = [
              "--flag"
              "value"
            ];
            importPaths = [ "${capnp.packages.capnpc-go}/include" ];
          }
        ];
        name = "raw";
      };
    in
    pkgs.runCommand "capnp-raw-plugin" { } ''
      test "$(cat ${generated}/raw/args.txt)" = "--flag value"
      test "$(cat ${generated}/raw/size.txt)" -gt 0
      touch "$out"
    '';

  generate-rejects-overlapping-plugins = testBuildFailure' {
    drv = capnp.generate {
      module = mainWithSchemas;
      plugins = [
        (capnp.plugins.ts { out = "gen"; })
        (capnp.plugins.ts { out = "gen"; })
      ];
    };
    expectedBuilderLogEntries = [ "more than one plugin wrote gen/acme/todo.ts" ];
  };

  eval =
    let
      evalMain =
        format:
        capnp.eval {
          module = mainWithSchemas;
          file = "acme/todo.capnp";
          name = "defaultTodo";
          inherit format;
        };
    in
    pkgs.runCommand "capnp-eval" { nativeBuildInputs = [ pkgs.jq ]; } ''
      jq -e '. == {"title": "Write tests", "priority": "high"}' ${evalMain "json"}
      test -s ${evalMain "binary"}
      touch "$out"
    '';
}
