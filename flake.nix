{
  description = "Repository-wide checks for codegen.nix, whose tools are each their own flake";

  # Each tool's flake is in its own subdirectory, and is published to FlakeHub
  # separately (e.g. "https://flakehub.com/f/lucperkins/codegen-buf/0.1").
  inputs.nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";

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
            pkgs = import inputs.nixpkgs { inherit system; };
          }
        );
    in
    {
      # Repository-wide checks over every Nix file, including the tool flakes
      # and examples. Each tool's tests are in its own flake.
      checks = forEachSupportedSystem (
        { pkgs, ... }:
        let
          src = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.fileFilter (f: f.hasExt "nix") ./.;
          };
          check =
            name: tool: command:
            pkgs.runCommand name { nativeBuildInputs = [ tool ]; } ''
              cd ${src}
              ${command}
              touch "$out"
            '';
        in
        {
          # Formatted with nixfmt (`nix fmt` fixes them).
          nix-format =
            check "nix-format" pkgs.nixfmt
              "find . -name '*.nix' -print0 | xargs -0 nixfmt --check";
          # No unused bindings or arguments.
          deadnix = check "deadnix" pkgs.deadnix "deadnix --fail .";
          # No statix lint warnings.
          statix = check "statix" pkgs.statix "statix check .";
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
