{
  description = "codegen.nix for Cap'n Proto: code generation with capnp compile, configured with Nix";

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

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ capnp }` for a given Nixpkgs.

        `capnp` replaces scripted `capnp compile` invocations with `module`, `request`, `generate`, `plugins` (presets for C++, Rust, Java, Go, and TypeScript),
        `schemas`, `check`, `eval`, `syncApp`, and `checkGenerated`.
      '';

      # Usage: capnp = (inputs.codegen-capnp.lib.mkCodegen pkgs).capnp;
      lib.mkCodegen = pkgs: { capnp = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.capnp`, alongside any other codegen.nix tools.
      overlays.default = helpers.codegenOverlay inputs.self.lib.mkCodegen;

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        import ./tests/checks.nix {
          inherit pkgs;
          expectFailure = helpers.expectFailure pkgs;
        }
      );

      # Cap'n Proto plugins that the presets use but Nixpkgs doesn't have.
      packages = forEachSupportedSystem ({ pkgs, ... }: pkgs.codegen.capnp.packages);

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
