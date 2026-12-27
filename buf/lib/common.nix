# Helpers for assembling generated code, syncing it into the working tree, and
# checking that the committed copy is up to date. The other codegen.nix tools have
# their own versions of this file, so a fix here may apply there too.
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

  # Normalize a path that must stay inside the project: "./gen/" becomes "gen",
  # and "" becomes ".". `syncApp` deletes files under these paths, so absolute
  # paths and paths containing ".." or ".git" are errors.
  relativePath =
    context: attr: path:
    let
      parts = lib.filter (s: s != "" && s != ".") (lib.splitString "/" path);
    in
    if lib.hasPrefix "/" path || lib.elem ".." parts || lib.elem ".git" parts then
      throw "${context}: `${attr}` must be a relative path inside the project, without \"..\" or \".git\": ${path}"
    else if parts == [ ] then
      "."
    else
      lib.concatStringsSep "/" parts;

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
    let
      dirs = lib.unique (map (relativePath "codegen.${tool}.generate" "out") outs);
    in
    # Report a bad `out` before any plugin runs.
    lib.deepSeq dirs pkgs.runCommand name
      {
        passthru = passthru // {
          outs = dirs;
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
  #
  # Replacing a directory deletes the files in it that weren't generated this
  # time. Those that match the last commit are deleted, since git can restore
  # them, and those that git ignores (such as build caches) are kept. If there
  # are any others, the program stops before it changes anything, unless it's
  # run with `--force`.
  syncApp =
    tool:
    {
      generated,
      clean ? true,
      subdir ? "",
    }:
    let
      relative = relativePath "codegen.${tool}.syncApp";
    in
    pkgs.writeShellApplication {
      name = "codegen-${tool}-sync";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.findutils
        pkgs.git
      ];
      text = ''
        force=false
        for arg in "$@"; do
          case "$arg" in
            --force) force=true ;;
            *)
              echo "usage: codegen-${tool}-sync [--force]" >&2
              exit 2
              ;;
          esac
        done

        generated=${generated}
        clean=${lib.boolToString clean}
        outs=(${lib.escapeShellArgs (map (relative "out") generated.outs)})

        in_git=true
        root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
          in_git=false
          root="$PWD"
        }
        cd "$root"/${lib.escapeShellArg (relative "subdir" subdir)}
        root="$(pwd -P)"

        # A symlink could still lead out of the project.
        for out in "''${outs[@]}"; do
          case "$(realpath -m "./$out")/" in
            "$root"/*) ;;
            *)
              echo "codegen: $out is a symlink to somewhere outside $root; nothing was changed" >&2
              exit 1
              ;;
          esac
        done

        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT
        export GIT_LITERAL_PATHSPECS=1

        # Decide what to delete in every directory before changing any of them.
        stale=()
        unsaved=()
        for out in "''${outs[@]}"; do
          if [ "$clean" = false ] || [ "$out" = . ]; then continue; fi
          if [ ! -e "./$out" ] && [ ! -L "./$out" ]; then continue; fi

          declare -A committed=() ignored=()
          if [ "$in_git" = true ]; then
            if git rev-parse --verify --quiet HEAD >/dev/null; then
              git ls-tree -r -z --name-only HEAD -- "$out" >"$tmp/committed"
              git diff -z --name-only --no-renames --relative HEAD -- "$out" >"$tmp/changed"
              while IFS= read -r -d "" f; do committed["$f"]=1; done <"$tmp/committed"
              while IFS= read -r -d "" f; do committed["$f"]=; done <"$tmp/changed"
            fi
            git ls-files -z --others --ignored --exclude-standard -- "$out" >"$tmp/ignored"
            while IFS= read -r -d "" f; do ignored["$f"]=1; done <"$tmp/ignored"
          fi

          find "./$out" ! -type d -print0 >"$tmp/found"
          while IFS= read -r -d "" f; do
            f="''${f#./}"
            if [ -e "$generated/$f" ] && [ ! -d "$generated/$f" ]; then continue; fi
            if [ -n "''${ignored["$f"]:-}" ]; then continue; fi
            stale+=("$f")
            if [ -z "''${committed["$f"]:-}" ]; then unsaved+=("$f"); fi
          done <"$tmp/found"
        done

        if [ "''${#unsaved[@]}" -gt 0 ] && [ "$force" = false ]; then
          {
            echo "codegen: these files aren't generated, and git can't restore them:"
            printf '  %s\n' "''${unsaved[@]:0:20}"
            if [ "''${#unsaved[@]}" -gt 20 ]; then
              echo "  ... and $((''${#unsaved[@]} - 20)) more"
            fi
            echo "Nothing was changed. Commit or move them, or pass --force to delete them."
          } >&2
          exit 1
        fi

        for f in "''${stale[@]}"; do
          rm -f "./$f"
          echo "codegen: removed $f"
        done
        for out in "''${outs[@]}"; do
          if [ "$clean" = true ] && [ "$out" != . ] && [ -d "./$out" ]; then
            find "./$out" -mindepth 1 -type d -empty -delete
          fi
          mkdir -p "./$out"
          cp -R --remove-destination "$generated/$out/." "./$out/"
          (cd "$generated/$out" && find . -print0) | (cd "./$out" && xargs -0 chmod u+w)
          echo "codegen: wrote $out"
        done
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
