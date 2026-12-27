{
  description = "codegen.nix for GraphQL: code generation, operation validation, and breaking-change detection, configured with Nix";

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

            `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ graphql }` for a given Nixpkgs.

            `graphql` replaces GraphQL tools' config files with `schema`, `documents`, `check`, `introspect`, `validate`, `breaking` and `diff` (GraphQL Inspector),
            `generate`, `plugins` (GraphQL Code Generator, genqlient, ariadne-codegen, and graphql-client), `syncApp`, and `checkGenerated`.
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

      # Usage: graphql = (inputs.codegen-graphql.lib.mkCodegen pkgs).graphql;
      lib.mkCodegen = pkgs: { graphql = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.graphql`, alongside any other codegen.nix tools.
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
