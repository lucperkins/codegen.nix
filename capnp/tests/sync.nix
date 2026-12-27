# Tests for `syncApp` and the `out` paths it writes to. Every codegen.nix tool
# has a copy of this file, because each has its own lib/common.nix.
{ pkgs }:

let
  inherit (pkgs) lib;
  common = import ../lib/common.nix { inherit pkgs; };

  generate =
    out:
    common.mergeOutputs {
      tool = "test";
      name = "sync-test-generated";
      outs = [ out ];
      parts = [
        (pkgs.runCommand "sync-test-part" { } ''
          mkdir -p "$out/${out}/sub"
          echo new > "$out/${out}/a.txt"
          echo new > "$out/${out}/sub/b.txt"
        '')
      ];
    };
  sync = args: lib.getExe (common.syncApp "test" ({ generated = generate "gen"; } // args));

  accepts = out: (builtins.tryEval (generate out).drvPath).success;
in
{
  out-stays-in-project =
    assert (generate "./gen//x/").outs == [ "gen/x" ];
    assert (generate "./").outs == [ "." ];
    assert accepts "a..b/gen";
    assert !accepts "../gen";
    assert !accepts "gen/../../x";
    assert !accepts "/gen";
    assert !accepts ".git/hooks";
    assert
      !(builtins.tryEval (sync {
        subdir = "../x";
      })).success;
    pkgs.runCommand "out-stays-in-project" { } "touch $out";

  sync-app = pkgs.runCommand "sync-app" { nativeBuildInputs = [ pkgs.git ]; } ''
    export HOME="$TMPDIR"
    git config --global user.name test
    git config --global user.email test@example.com
    git config --global init.defaultBranch main

    # A repo with a committed file in gen that isn't generated.
    fresh() {
      rm -rf "$TMPDIR/repo"
      mkdir -p "$TMPDIR/repo/gen/sub"
      cd "$TMPDIR/repo"
      git init -q
      echo '*.cache' > .gitignore
      echo old > gen/a.txt
      echo old > "gen/sub/old file.txt"
      git add -A
      git commit -qm init
    }
    refuses() {
      if "$@" 2> "$TMPDIR/err"; then
        echo "expected a refusal: $*" >&2
        exit 1
      fi
    }

    # Files that git can restore are replaced, and ignored files are kept.
    fresh
    echo keep > gen/x.cache
    ${sync { }}
    test "$(cat gen/a.txt)" = new
    test "$(cat gen/sub/b.txt)" = new
    test -w gen/a.txt
    test ! -e "gen/sub/old file.txt"
    test -e gen/x.cache

    # The generated files are uncommitted now, which doesn't block another run.
    ${sync { }}

    # An untracked file stops it before anything changes.
    fresh
    echo mine > gen/mine.txt
    refuses ${sync { }}
    grep -q 'gen/mine.txt' "$TMPDIR/err"
    test "$(cat gen/a.txt)" = old
    test -e "gen/sub/old file.txt"
    test -e gen/mine.txt
    # So does one that's staged but not committed.
    git add gen/mine.txt
    refuses ${sync { }}
    test -e gen/mine.txt
    ${sync { }} --force
    test ! -e gen/mine.txt
    test "$(cat gen/a.txt)" = new

    # So does a committed file with uncommitted changes.
    fresh
    echo edited > "gen/sub/old file.txt"
    refuses ${sync { }}
    test "$(cat "gen/sub/old file.txt")" = edited

    # `clean = false` deletes nothing.
    ${sync { clean = false; }}
    test "$(cat "gen/sub/old file.txt")" = edited
    test "$(cat gen/a.txt)" = new

    # `out = "."` never deletes anything.
    fresh
    echo mine > mine.txt
    ${sync { generated = generate "./"; }}
    test -e mine.txt
    test -e "gen/sub/old file.txt"
    test "$(cat a.txt)" = new

    # With `subdir`, paths are relative to it, wherever it's run from.
    fresh
    mkdir -p nested/gen
    echo old > nested/gen/old.txt
    git add -A
    git commit -qm nested
    cd gen
    ${sync { subdir = "nested"; }}
    cd ..
    test ! -e nested/gen/old.txt
    test "$(cat nested/gen/a.txt)" = new
    test "$(cat gen/a.txt)" = old

    # A symlink out of the project isn't followed.
    fresh
    rm -r gen
    mkdir -p "$TMPDIR/outside"
    echo mine > "$TMPDIR/outside/mine.txt"
    ln -s "$TMPDIR/outside" gen
    refuses ${sync { }} --force
    test -e "$TMPDIR/outside/mine.txt"
    test ! -e "$TMPDIR/outside/a.txt"

    # Outside git, nothing can be restored.
    mkdir -p "$TMPDIR/plain/gen"
    cd "$TMPDIR/plain"
    ${sync { }}
    echo mine > gen/mine.txt
    refuses ${sync { }}
    test -e gen/mine.txt

    refuses ${sync { }} --unknown

    touch "$out"
  '';
}
