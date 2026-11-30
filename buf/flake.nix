{
  description = "codegen.nix for buf: Protobuf code generation, configured with Nix";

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

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns `{ buf }` for a given Nixpkgs.

        `buf` replaces `buf.yaml`, `buf.gen.yaml`, and `buf.lock` with `module`, `fetchBsr`, `image`, `generate`, `plugins` (presets for Go, Python, Rust, and JavaScript),
        `lint`, `breaking`, `formatCheck`, `formatApp`, `syncApp`, and `checkGenerated`.
      '';

      # Usage: buf = (inputs.codegen-buf.lib.mkCodegen pkgs).buf;
      lib.mkCodegen = pkgs: { buf = import ./lib { inherit pkgs; }; };

      # Adds `pkgs.codegen.buf`, alongside any other codegen.nix tools.
      overlays.default = helpers.codegenOverlay inputs.self.lib.mkCodegen;

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        import ./tests/checks.nix {
          inherit pkgs;
          expectFailure = helpers.expectFailure pkgs;
        }
      );

      # protoc plugins that the presets use but Nixpkgs doesn't have.
      packages = forEachSupportedSystem ({ pkgs, ... }: pkgs.codegen.buf.packages);

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
