# Flake boilerplate shared by the root flake and each tool's flake.
{
  nixpkgs,
  flake-schemas,
  overlays ? [ ],
}:

let
  inherit (nixpkgs) lib;
in
rec {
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
        pkgs = import nixpkgs { inherit system overlays; };
      }
    );

  # A check that passes when `drv` fails to build with `pattern` in its log.
  expectFailure =
    pkgs: drv: pattern:
    pkgs.runCommand "${drv.name}-fails" { failed = pkgs.testers.testBuildFailure drv; } ''
      grep -q ${lib.escapeShellArg pattern} "$failed/testBuildFailure.log"
      touch "$out"
    '';

  # Declaring `schemas` replaces Determinate Nix's defaults, so this includes
  # the default schemas for the other outputs these flakes have, plus one for
  # `lib`, documented by `libDoc`.
  schemas = libDoc: {
    inherit (flake-schemas.exportedSchemas)
      checks
      formatter
      overlays
      packages
      schemas
      ;
    lib = {
      version = 1;
      doc = libDoc;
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

  # An overlay that adds `tools` (a function of the final package set) to
  # `pkgs.codegen`, keeping whatever other tools' overlays put there.
  codegenOverlay = tools: final: prev: { codegen = (prev.codegen or { }) // tools final; };
}
