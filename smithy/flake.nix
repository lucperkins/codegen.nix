{
  description = "codegen.nix for Smithy: code generation, linting, and breaking-change detection, configured with Nix";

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

            `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ smithy }` for a given Nixpkgs.

            `smithy` replaces smithy-build.json with `model`, `validate`, `lint`, `format`, `breaking`, `ast`, `generate`,
            `plugins` (OpenAPI, TypeScript, Rust, and Java), `maven` and `lockApp` (Maven dependencies), `syncApp`, and `checkGenerated`.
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

      # Usage: smithy = (inputs.codegen-smithy.lib.mkCodegen pkgs).smithy;
      lib.mkCodegen = pkgs: { smithy = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.smithy`, alongside any other codegen.nix tools.
      overlays.default = final: prev: {
        codegen = (prev.codegen or { }) // inputs.self.lib.mkCodegen final;
      };

      checks = forEachSupportedSystem (
        { pkgs }:
        import ./tests/checks.nix { inherit pkgs; }
        // import ./tests/sync.nix { inherit pkgs; }
        // {
          # Nix files are formatted with nixfmt (`nix fmt` fixes them).
          nix-format = pkgs.nixfmt-tree.check ./.;
        }
      );

      formatter = forEachSupportedSystem ({ pkgs }: pkgs.nixfmt-tree);
    };
}
