{
  description = "codegen.nix";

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
          nix-format = pkgs.nixfmt-tree.check ./.;
          # No unused bindings or arguments.
          deadnix = check "deadnix" pkgs.deadnix "deadnix --fail .";
          # No statix lint warnings.
          statix = check "statix" pkgs.statix "statix check .";
        }
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
