# Helpers shared by every codegen.nix tool: assembling generated code,
# syncing it into the working tree, and checking that the committed copy is up
# to date. Each takes the tool's name, which goes into derivation names and
# messages.
{
  pkgs,
  lib ? pkgs.lib,
}:

rec {
  # A path segment that is safe for any module name.
  sanitize = lib.replaceStrings [ "/" ":" "@" " " ] [ "_" "_" "_" "_" ];

  # Transitive `deps` of a module, deduplicated by name.
  depClosure =
    m:
    let
      entries = map (d: {
        key = d.name;
        mod = d;
      });
    in
    map (x: x.mod) (
      builtins.genericClosure {
        startSet = entries m.deps;
        operator = x: entries x.mod.deps;
      }
    );

  # Merge the outputs of one derivation per plugin into the result of
  # `generate`, failing if two plugins write the same file. `outs` is the list
  # of each plugin's `out` directory, which `syncApp` and `checkGenerated` use.
  mergeOutputs =
    {
      tool,
      name,
      parts,
      outs,
      passthru ? { },
    }:
    pkgs.runCommand name
      {
        passthru = passthru // {
          outs = lib.unique outs;
          plugins = parts;
        };
      }
      ''
        mkdir -p "$out"
        for dir in ${lib.escapeShellArgs parts}; do
          (cd "$dir" && find . -type f) | while read -r file; do
            if [ -e "$out/$file" ]; then
              echo "codegen.${tool}.generate: more than one plugin wrote ''${file#./}" >&2
              exit 1
            fi
          done || exit 1
          # Not `cp --no-preserve=mode`, which sets an ACL on each file, and
          # some filesystems (a Linux builder's view of the macOS store)
          # refuse that.
          cp -R "$dir/." "$out/"
          chmod -R u+w "$out"
        done
      '';

  # A program that copies the output of `generate` into the working tree,
  # replacing each plugin's `out` directory (unless `clean = false`). Each `out`
  # is relative to the git root plus `subdir` (set `subdir` when the flake lives
  # in a subdirectory of its repo).
  syncApp =
    tool:
    {
      generated,
      clean ? true,
      subdir ? "",
    }:
    pkgs.writeShellApplication {
      name = "codegen-${tool}-sync";
      runtimeInputs = [ pkgs.git ];
      text = ''
        root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"${
          lib.optionalString (subdir != "") "/${subdir}"
        }
        ${lib.concatMapStrings (out: ''
          dest="$root/${out}"
          ${lib.optionalString (clean && out != "." && out != "") ''rm -rf "$dest"''}
          mkdir -p "$dest"
          cp -R ${generated}/${out}/. "$dest/"
          chmod -R u+w "$dest"
          echo "codegen: wrote ${out}"
        '') generated.outs}
      '';
    };

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces.
  checkGenerated =
    tool:
    { generated, src }:
    pkgs.runCommand "codegen-${tool}-check-generated" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
      status=0
      ${lib.concatMapStrings (out: ''
        if ! diff -ruN ${src}/${out} ${generated}/${out}; then
          status=1
        fi
      '') generated.outs}
      if [ "$status" -ne 0 ]; then
        echo "codegen: generated code is out of date; run the sync app and commit the result" >&2
        exit 1
      fi
      touch "$out"
    '';
}
