{
  description = "A codegen.nix FlatBuffers example: TODO lists written and read in Go, Rust, and TypeScript, all from one schema";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Just the flatbuffers tool. Outside this repo, use e.g.
    # "https://flakehub.com/f/lucperkins/codegen-flatbuffers/0.1", or
    # "https://flakehub.com/f/lucperkins/codegen.nix/0.1" for every tool.
    codegen = {
      url = "path:../../flatbuffers";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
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
                # Adds `pkgs.codegen`.
                inputs.codegen.overlays.default
                # Adds `pkgs.todos`.
                inputs.self.overlays.default
              ];
            };
          }
        );

      # This flake lives in a subdirectory of the codegen.nix repo, so the app that
      # writes to the working tree needs to know where it is. Omit at a repo root.
      subdir = "examples/flatbuffers";

      app = program: {
        type = "app";
        inherit program;
      };
    in
    {
      # Declaring `schemas` replaces Determinate Nix's defaults, so include the
      # defaults for the outputs this flake has.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          apps
          checks
          formatter
          overlays
          packages
          schemas
          ;
      };

      # Adds `pkgs.todos`: this project's schemas, generated code, and programs.
      overlays.default = final: _prev: {
        todos =
          let
            fb = final.codegen.flatbuffers;

            # `-I common`: the dependency module. In a real project this would
            # often be a flake input, pinned by flake.lock.
            common = fb.module {
              name = "acme-common";
              src = ./common;
            };

            # The schema files you'd pass to flatc, with `common` as an include
            # path.
            todo = fb.module {
              name = "acme-todo";
              src = ./schema;
              deps = [ common ];
            };

            # `flatc --rust ...`, `flatc --go ...`, `flatc --ts ...`, each with its
            # own `-o`. Each language's generated code lives next to the code that
            # uses it. `--gen-all` also generates `common`, which the programs
            # need in order to compile (the `ts` preset always passes it).
            generated = fb.generate {
              module = todo;
              plugins = with fb.plugins; [
                # A mod.rs tree, one module per namespace.
                (rust {
                  out = "programs/rust/src/gen";
                  args = [
                    "--gen-all"
                    "--rust-module-root-file"
                  ];
                })
                # Packages per namespace, importing each other under the Go
                # module's path.
                (go {
                  out = "programs/go/gen";
                  args = [
                    "--gen-all"
                    "--go-module-name"
                    "example.com/todos/gen"
                  ];
                })
                (ts { out = "programs/ts/src/gen"; })
              ];
            };

            programs = {
              todos-go = final.callPackage ./programs/go { };
              todos-rust = final.callPackage ./programs/rust { };
              todos-ts = final.callPackage ./programs/ts { };
            };

            # A program's `write` output, as a file.
            written =
              name:
              final.runCommand "${name}.bin" { } ''
                ${final.lib.getExe programs.${name}} write > "$out"
              '';

            # `flatc -b schema/acme/todo.fbs data/todos.json`: JSON to a binary
            # buffer, checked against the schema.
            fixture = fb.toBinary {
              module = todo;
              file = "acme/todo.fbs";
              json = ./data/todos.json;
            };

            # `flatc -t --strict-json schema/acme/todo.fbs -- <buffer>`: a binary
            # buffer back to JSON.
            toJson =
              binary:
              fb.toJson {
                module = todo;
                file = "acme/todo.fbs";
                inherit binary;
              };
          in
          {
            inherit
              todo
              generated
              programs
              written
              fixture
              toJson
              ;
          };
      };

      packages = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        p.programs
        // {
          # `flatc -b --schema`: binary schemas (.bfbs), one per schema file.
          schema = pkgs.codegen.flatbuffers.schema p.todo;
          inherit (p) generated fixture;
        }
      );

      apps = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
          exe = name: pkgs.lib.getExe p.programs.${name};
        in
        {
          # The whole pipeline: nix run
          default = app (
            pkgs.lib.getExe (
              pkgs.writeShellApplication {
                name = "todos-demo";
                text = ''
                  step() {
                    if [ -t 1 ]; then
                      printf '\n\033[1m%s\033[0m\n' "$1"
                    else
                      printf '\n== %s\n' "$1"
                    fi
                  }

                  step "todos-rust write | todos-go read"
                  ${exe "todos-rust"} write | ${exe "todos-go"} read

                  step "todos-go write | todos-ts read"
                  ${exe "todos-go"} write | ${exe "todos-ts"} read

                  step "todos-ts write | todos-rust read"
                  ${exe "todos-ts"} write | ${exe "todos-rust"} read

                  step "data/todos.json, converted to a buffer with flatc -b, | todos-go read"
                  ${exe "todos-go"} read < ${p.fixture}

                  step "todos-ts write, converted back to JSON with flatc -t"
                  cat ${p.toJson (p.written "todos-ts")}
                '';
              }
            )
          );

          # `flatc --rust/--go/--ts ...`: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.codegen.flatbuffers.syncApp {
                inherit (p) generated;
                inherit subdir;
              }
            )
          );
        }
        // pkgs.lib.mapAttrs (_: drv: app (pkgs.lib.getExe drv)) p.programs
      );

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
          names = builtins.attrNames p.programs;
          exe = name: pkgs.lib.getExe p.programs.${name};

          # What `read` prints for each list, in every language.
          expectedWritten = pkgs.writeText "written.txt" ''
            3 todos
            [x] 1 Write the schema (High, due 2026-12-01)
            [x] 2 Generate code for every language (Medium)
            [ ] 3 Ship it (Low, due 2026-12-24)
          '';
          expectedFixture = pkgs.writeText "fixture.txt" ''
            2 todos
            [ ] a Read a todo list from JSON (Medium, due 2027-01-15)
            [x] b Print it in every language (High)
          '';
        in
        {
          # Nix files are formatted with nixfmt (`nix fmt` fixes them).
          nix-format =
            pkgs.runCommand "nix-format"
              {
                src = pkgs.lib.sources.sourceFilesBySuffices ./. [ ".nix" ];
                nativeBuildInputs = [ pkgs.nixfmt ];
              }
              ''
                find "$src" -name '*.nix' -print0 | xargs -0 nixfmt --check
                touch "$out"
              '';

          # `flatc` with no output: every schema compiles.
          schema = pkgs.codegen.flatbuffers.check p.todo;
          # `flatc --conform`. In a real project, check against your main branch, e.g.
          # against = pkgs.codegen.flatbuffers.module { name = "acme-todo"; src = "${inputs.main}/schema"; deps = [ common ]; };
          breaking = pkgs.codegen.flatbuffers.breaking {
            module = p.todo;
            against = p.todo;
          };
          generated = pkgs.codegen.flatbuffers.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };

          # Every program reads every program's buffer, and the fixture
          # converted from JSON. Every program's buffer converts back to the
          # same JSON, and the fixture survives the round trip.
          interop =
            pkgs.runCommand "todos-interop"
              {
                nativeBuildInputs = [
                  pkgs.diffutils
                  pkgs.jq
                ];
              }
              ''
                ${pkgs.lib.concatMapStrings (writer: ''
                  ${pkgs.lib.concatMapStrings (reader: ''
                    echo "${writer} write | ${reader} read"
                    ${exe reader} read < ${p.written writer} | diff -u ${expectedWritten} -
                  '') names}
                  jq -e --slurpfile a ${p.toJson (p.written writer)} \
                    '. == $a[0]' ${p.toJson (p.written (builtins.head names))}
                '') names}
                ${pkgs.lib.concatMapStrings (reader: ''
                  echo "data/todos.json | ${reader} read"
                  ${exe reader} read < ${p.fixture} | diff -u ${expectedFixture} -
                '') names}
                jq -e --slurpfile a ${p.toJson p.fixture} '. == $a[0]' ${./data/todos.json}
                touch "$out"
              '';
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.programs
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
