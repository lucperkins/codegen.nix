{
  description = "codegen.nix: schema-driven code generation tools, configured with Nix";

  # Each tool is its own flake in a subdirectory (use e.g.
  # "github:lucperkins/codegen.nix?dir=buf" for just one). This flake combines
  # them all.
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
    buf = {
      url = "path:./buf";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    capnp = {
      url = "path:./capnp";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
  };

  outputs =
    inputs:
    let
      helpers = import ./lib/flake.nix { inherit (inputs) nixpkgs flake-schemas; };
      inherit (helpers) forEachSupportedSystem;
      inherit (inputs.nixpkgs) lib;
      tools = [
        "buf"
        "capnp"
      ];
      eachTool = f: map (name: f name inputs.${name}) tools;
    in
    {
      schemas = helpers.schemas ''
        The `lib` output provides codegen.nix's system-independent Nix functions.

        `lib.mkCodegen pkgs` (also available as `pkgs.codegen` via `overlays.default`) returns codegen.nix for a given Nixpkgs, with one attribute per tool:
        `buf` for Protobuf with buf, and `capnp` for Cap'n Proto. Each tool is also its own flake, in the subdirectory of the same name.
      '';

      # Usage: codegen = inputs.codegen.lib.mkCodegen pkgs;
      lib.mkCodegen = pkgs: lib.mergeAttrsList (eachTool (_: tool: tool.lib.mkCodegen pkgs));

      # Adds `pkgs.codegen`, with every tool.
      overlays.default = lib.composeManyExtensions (eachTool (_: tool: tool.overlays.default));

      packages = forEachSupportedSystem (
        { system, ... }: lib.mergeAttrsList (eachTool (_: tool: tool.packages.${system}))
      );

      # Repository-wide checks. Each tool's tests are in its own flake.
      checks = forEachSupportedSystem (
        { pkgs, ... }:
        {
          # Every Nix file in the repo, including the tool flakes and examples,
          # is formatted with nixfmt (`nix fmt -- <files>` fixes them).
          nix-format =
            let
              src = lib.fileset.toSource {
                root = ./.;
                fileset = lib.fileset.fileFilter (f: f.hasExt "nix") ./.;
              };
            in
            pkgs.runCommand "nix-format" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
              cd ${src}
              find . -name '*.nix' -print0 | xargs -0 nixfmt --check
              touch "$out"
            '';
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt);
    };
}
