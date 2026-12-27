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
            pkgs = import inputs.nixpkgs { inherit system; };
          }
        );
    in
    {
      checks = forEachSupportedSystem (
        { pkgs }:
        let
          src = lib.fileset.toSource {
            root = ./.;
            fileset = lib.fileset.unions [
              (lib.fileset.fileFilter (f: f.hasExt "nix") ./.)
              ./.github
            ];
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
          nix-format = pkgs.nixfmt-tree.check ./.;
          deadnix = check "deadnix" pkgs.deadnix "deadnix --fail .";
          statix = check "statix" pkgs.statix "statix check .";
          zizmor = check "zizmor" pkgs.zizmor "zizmor --offline --no-progress .";
        }
      );

      formatter = forEachSupportedSystem ({ pkgs }: pkgs.nixfmt-tree);
    };
}
