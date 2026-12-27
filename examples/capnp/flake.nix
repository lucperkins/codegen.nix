{
  description = "A codegen.nix Cap'n Proto example: a Go program writes a TODO list and a Rust program reads it, both from one schema";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Just the capnp tool. Outside this repo, use e.g.
    # "https://flakehub.com/f/lucperkins/codegen-capnp/0.1", or
    # "https://flakehub.com/f/lucperkins/codegen.nix/0.1" for every tool.
    codegen = {
      url = "path:../../capnp";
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
      subdir = "examples/capnp";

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
            inherit (final.codegen) capnp;

            # `-I common` (a dependency module). In a real project this would
            # often be a flake input, e.g. `src = inputs.acme-schemas;`, pinned by
            # flake.lock. Its files import "/go.capnp" for their Go annotations,
            # so it depends on go-capnp's annotation schema.
            common = capnp.module {
              name = "acme-common";
              src = ./common;
              deps = [ capnp.schemas.go ];
            };

            # `--src-prefix=schema -I schema -I common schema/**/*.capnp`
            todo = capnp.module {
              name = "acme-todo";
              src = ./schema;
              deps = [
                common
                capnp.schemas.go
              ];
            };

            # `-ogo:go/gen -orust:rust/src/gen`. Each language's generated code
            # lives next to the code that uses it.
            plugins = with capnp.plugins; [
              (go { out = "go/gen"; })
              (rust { out = "rust/src/gen"; })
            ];

            # `capnp compile` only generates the files you pass it, and so does
            # `generate`, but the Go and Rust code for `todo` imports the code for
            # `common`. So generate both modules with the same plugins and merge
            # them into one tree for `syncApp` and `checkGenerated`.
            parts = map (module: capnp.generate { inherit module plugins; }) [
              common
              todo
            ];
            generated =
              final.runCommand "todos-generated"
                { passthru.outs = final.lib.unique (final.lib.concatMap (p: p.outs) parts); }
                ''
                  mkdir "$out"
                  for part in ${final.lib.escapeShellArgs parts}; do
                    cp -R "$part/." "$out/"
                    chmod -R u+w "$out"
                  done
                '';

            # `capnp eval -obinary schema/acme/todo/todo.capnp sampleTodos`: the
            # sample TodoList from the schema, as a message the programs can read.
            sample = capnp.eval {
              module = todo;
              file = "acme/todo/todo.capnp";
              name = "sampleTodos";
              format = "binary";
            };

            programs = {
              todos-go = final.callPackage ./go { };
              todos-rust = final.callPackage ./rust { };
            };

            # The Go program's output piped into the Rust program.
            demo = final.writeShellApplication {
              name = "todos-demo";
              text = ''
                ${final.lib.getExe programs.todos-go} "$@" | ${final.lib.getExe programs.todos-rust}
              '';
            };
          in
          {
            inherit
              todo
              generated
              sample
              programs
              demo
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
          inherit (p) generated sample;
          default = p.demo;
        }
      );

      apps = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        {
          # Go writes a TodoList, Rust reads it: nix run, or nix run -- "high:Do it"
          default = app (pkgs.lib.getExe p.demo);

          # `capnp compile -ogo:... -orust:...`: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.codegen.capnp.syncApp {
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
          todos-go = pkgs.lib.getExe p.programs.todos-go;
          todos-rust = pkgs.lib.getExe p.programs.todos-rust;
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

          # `capnp compile` with no output: every schema parses and typechecks.
          schema = pkgs.codegen.capnp.check p.todo;

          generated = pkgs.codegen.capnp.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };

          # A message written by Go reads back the same in Rust.
          interop = pkgs.runCommand "todos-interop" { } ''
            ${todos-go} "high:Fix the build" "Water the plants" > todos.bin
            ${todos-rust} < todos.bin | tee output.txt
            grep -qF '[ ] 1  Fix the build (high)' output.txt
            grep -qF '[ ] 2  Water the plants (medium)' output.txt
            grep -qF '2 todos, 0 done' output.txt
            touch "$out"
          '';

          # The sample in the schema, evaluated by `capnp eval`, reads in Rust,
          # and reads the same as the copy compiled into the Go program.
          sample = pkgs.runCommand "todos-sample" { } ''
            ${todos-rust} < ${p.sample} | tee output.txt
            grep -qF '[x] 1  Write the schema (high)' output.txt
            grep -qF '[ ] 3  Ship it (low), due 2027-01-15' output.txt
            grep -qF '3 todos, 2 done' output.txt
            ${todos-go} | ${todos-rust} > from-go.txt
            diff output.txt from-go.txt
            touch "$out"
          '';
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.programs
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
