{
  description = "codegen.nix for OpenAPI: code generation, linting, and breaking-change detection, configured with Nix";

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

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ openapi }` for a given Nixpkgs.

        `openapi` replaces OpenAPI tools' config files with `spec`, `bundle`, `validate`, `lint` (vacuum), `breaking` and `changelog` (oasdiff),
        `generate`, `plugins` (openapi-generator, oapi-codegen, openapi-python-client, and openapi-typescript), `syncApp`, and `checkGenerated`.
      '';

      # Usage: openapi = (inputs.codegen-openapi.lib.mkCodegen pkgs).openapi;
      lib.mkCodegen = pkgs: { openapi = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.openapi`, alongside any other codegen.nix tools.
      overlays.default = helpers.codegenOverlay inputs.self.lib.mkCodegen;

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        import ./tests/checks.nix {
          inherit pkgs;
          expectFailure = helpers.expectFailure pkgs;
        }
      );

      # Generators that the presets use but Nixpkgs doesn't have.
      packages = forEachSupportedSystem ({ pkgs, ... }: pkgs.codegen.openapi.packages);

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
