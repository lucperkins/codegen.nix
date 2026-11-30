{
  description = "codegen.nix for GraphQL: code generation, operation validation, and breaking-change detection, configured with Nix";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
  };

  outputs =
    inputs:
    let
      helpers = import ../lib/flake.nix {
        inherit (inputs) nixpkgs flake-schemas;
        overlays = [ inputs.self.overlays.default ];
      };
      inherit (helpers) forEachSupportedSystem;
    in
    {
      schemas = helpers.schemas ''
        The `lib` output provides codegen.nix's system-independent Nix functions.

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ graphql }` for a given Nixpkgs.

        `graphql` replaces GraphQL tools' config files with `schema`, `documents`, `check`, `introspect`, `validate`, `breaking` and `diff` (GraphQL Inspector),
        `generate`, `plugins` (GraphQL Code Generator, genqlient, ariadne-codegen, and graphql-client), `syncApp`, and `checkGenerated`.
      '';

      # Usage: graphql = (inputs.codegen-graphql.lib.mkCodegen pkgs).graphql;
      lib.mkCodegen = pkgs: { graphql = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.graphql`, alongside any other codegen.nix tools.
      overlays.default = helpers.codegenOverlay inputs.self.lib.mkCodegen;

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        import ./tests/checks.nix {
          inherit pkgs;
          expectFailure = helpers.expectFailure pkgs;
        }
      );

      # Generators that the presets use but Nixpkgs doesn't have.
      packages = forEachSupportedSystem ({ pkgs, ... }: pkgs.codegen.graphql.packages);

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
