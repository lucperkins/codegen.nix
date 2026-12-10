{
  description = "A codegen.nix Cap'n Proto example: a Go program writes a TODO list and a Rust program reads it, both from one schema";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Just the capnp tool. Outside this repo, use e.g.
    # "github:lucperkins/codegen.nix?dir=capnp", or "github:lucperkins/codegen.nix"
    # for every tool.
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
              # Adds `pkgs.codegen`.
              overlays = [ inputs.codegen.overlays.default ];
            };
          }
        );

      # This flake lives in a subdirectory of the codegen.nix repo, so the app that
      # writes to the working tree needs to know where it is. Omit at a repo root.
      subdir = "examples/capnp";

      project =
        pkgs:
        let
          inherit (pkgs.codegen) capnp;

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
            pkgs.runCommand "todos-generated"
              { passthru.outs = pkgs.lib.unique (pkgs.lib.concatMap (p: p.outs) parts); }
              ''
                mkdir "$out"
                for part in ${pkgs.lib.escapeShellArgs parts}; do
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
            todos-go = pkgs.callPackage ./go { };
            todos-rust = pkgs.callPackage ./rust { };
          };

          # The Go program's output piped into the Rust program.
          demo = pkgs.writeShellApplication {
            name = "todos-demo";
            text = ''
              ${pkgs.lib.getExe programs.todos-go} "$@" | ${pkgs.lib.getExe programs.todos-rust}
            '';
          };
        in
        {
          inherit
            capnp
            todo
            generated
            sample
            programs
            demo
            ;
        };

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
          packages
          schemas
          ;
      };

      packages = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = project pkgs;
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
          p = project pkgs;
        in
        {
          # Go writes a TodoList, Rust reads it: nix run, or nix run -- "high:Do it"
          default = app (pkgs.lib.getExe p.demo);

          # `capnp compile -ogo:... -orust:...`: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              p.capnp.syncApp {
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
          p = project pkgs;
          todos-go = pkgs.lib.getExe p.programs.todos-go;
          todos-rust = pkgs.lib.getExe p.programs.todos-rust;
        in
        {
          # `capnp compile` with no output: every schema parses and typechecks.
          schema = p.capnp.check p.todo;

          generated = p.capnp.checkGenerated {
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

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
