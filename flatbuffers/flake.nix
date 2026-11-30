{
  description = "codegen.nix for FlatBuffers: code generation, breaking-change detection, and data conversion with flatc, configured with Nix";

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

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ flatbuffers }` for a given Nixpkgs.

        `flatbuffers` replaces scripted flatc invocations with `module`, `schema`, `check`, `generate`, `plugins` (presets for every flatc language),
        `breaking`, `toBinary`, `toJson`, `syncApp`, and `checkGenerated`.
      '';

      # Usage: flatbuffers = (inputs.codegen-flatbuffers.lib.mkCodegen pkgs).flatbuffers;
      lib.mkCodegen = pkgs: { flatbuffers = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.flatbuffers`, alongside any other codegen.nix tools.
      overlays.default = helpers.codegenOverlay inputs.self.lib.mkCodegen;

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        import ./tests/checks.nix {
          inherit pkgs;
          expectFailure = helpers.expectFailure pkgs;
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
