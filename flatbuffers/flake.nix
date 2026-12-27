{
  description = "codegen.nix for FlatBuffers: code generation, breaking-change detection, and data conversion with flatc, configured with Nix";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
  };

  outputs =
    inputs:
    let
      inherit (inputs.nixpkgs) lib;
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forEachSupportedSystem =
        f:
        lib.genAttrs systems (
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
      # Declaring `schemas` replaces Determinate Nix's defaults, so this includes
      # the default schemas for this flake's other outputs, plus one for `lib`.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          checks
          formatter
          overlays
          schemas
          ;
        lib = {
          version = 1;
          doc = ''
            The `lib` output provides codegen.nix's system-independent Nix functions.

            `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ flatbuffers }` for a given Nixpkgs.

            `flatbuffers` replaces scripted flatc invocations with `module`, `schema`, `check`, `generate`, `plugins` (presets for every flatc language),
            `breaking`, `toBinary`, `toJson`, `syncApp`, and `checkGenerated`.
          '';
          inventory = output: {
            children = builtins.mapAttrs (name: value: {
              what = "library function";
              shortDescription =
                {
                  mkCodegen = "Instantiate codegen.nix for a Nixpkgs package set";
                }
                .${name} or "";
              evalChecks.isFunction = builtins.isFunction value;
            }) output;
          };
        };
      };

      # Usage: flatbuffers = (inputs.codegen-flatbuffers.lib.mkCodegen pkgs).flatbuffers;
      lib.mkCodegen = pkgs: { flatbuffers = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.flatbuffers`, alongside any other codegen.nix tools.
      overlays.default = final: prev: {
        codegen = (prev.codegen or { }) // inputs.self.lib.mkCodegen final;
      };

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        import ./tests/checks.nix { inherit pkgs; }
        // import ./tests/sync.nix { inherit pkgs; }
        // {
          # Nix files are formatted with nixfmt (`nix fmt` fixes them).
          nix-format =
            pkgs.runCommand "nix-format"
              {
                src = lib.sources.sourceFilesBySuffices ./. [ ".nix" ];
                nativeBuildInputs = [ pkgs.nixfmt ];
              }
              ''
                find "$src" -name '*.nix' -print0 | xargs -0 nixfmt --check
                touch "$out"
              '';
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
