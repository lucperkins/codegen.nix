# codegen.nix for FlatBuffers: code generation, breaking-change detection,
# and data conversion with flatc, configured with Nix.
#
# FlatBuffers has no config file. Projects usually script flatc instead
# (include paths, one flag per language, `-o`) in a Makefile, CMake, or
# build.rs. Here a module is plain Nix, its includes are other modules pinned by
# your flake, and every flatc invocation is a derivation.
{
  pkgs,
  lib ? pkgs.lib,
  flatbuffers ? pkgs.flatbuffers,
}:

let
  plugins = import ./plugins.nix;
  common = import ../../lib/common.nix { inherit pkgs lib; };
  inherit (common) sanitize depClosure;

  flatc = lib.getExe' flatbuffers "flatc";

  # Only copy .fbs files from local paths so that unrelated edits elsewhere in
  # the repo don't trigger rebuilds. Store paths are used as is.
  fbsSource =
    src:
    if builtins.isPath src then
      lib.fileset.toSource {
        root = src;
        fileset = lib.fileset.fileFilter (f: f.hasExt "fbs") src;
      }
    else
      src;

  isModule = x: builtins.isAttrs x && (x._type or null) == "codegen-flatbuffers-module";

  # Accept a module, or anything usable as a source tree, as a dependency.
  toModule =
    x:
    if isModule x then
      x
    else
      module {
        name = if builtins.isPath x then baseNameOf x else (x.name or (baseNameOf (toString x)));
        src = x;
      };

  includeDirs = m: [ m.src ] ++ map (d: d.src) (depClosure m);
  includeArgs = m: lib.concatMapStringsSep " " (p: "-I ${p}") (includeDirs m);

  # flatc flags that every invocation on the module gets.
  moduleArgs = m: lib.optionalString m.requireExplicitIds "--require-explicit-ids";

  # Shell snippet that sets `files` to the module's schema files, relative to
  # its `src`. Commands run from `src`, so includes resolve relative to it.
  listFiles =
    m:
    if m.files != null then
      "files=(${lib.escapeShellArgs m.files})"
    else
      ''
        mapfile -t files < <(find . -name '*.fbs' -type f -printf '%P\n' | LC_ALL=C sort)
        if [ "''${#files[@]}" -eq 0 ]; then
          echo "codegen.flatbuffers: no .fbs files in ${m.name}" >&2
          exit 1
        fi
      '';

  # --- public API ----------------------------------------------------------

  # A FlatBuffers module: a directory of schemas plus the modules it includes.
  #
  #   name                Identifier for the module (used in derivation names).
  #   src                 Root directory of the .fbs files. It's an include
  #                       path, so files include each other relative to it.
  #   deps                Other modules (or plain source trees) whose roots are
  #                       include paths, replacing `-I` flags. Only `src`'s
  #                       files are compiled.
  #   files               Files to compile, relative to `src`. Defaults to
  #                       every .fbs file under `src`.
  #   requireExplicitIds  Require `(id: N)` on every table field
  #                       (`--require-explicit-ids`), so fields can be
  #                       reordered in the source without breaking the format.
  module =
    {
      name,
      src,
      deps ? [ ],
      files ? null,
      requireExplicitIds ? false,
    }:
    {
      _type = "codegen-flatbuffers-module";
      inherit name files requireExplicitIds;
      src = fbsSource src;
      deps = map toModule deps;
    };

  # Compile a module into binary schemas (.bfbs, FlatBuffers' reflection
  # format), one per schema file, like `flatc -b --schema`. They're
  # FlatBuffers' equivalent of a buf image, and `breaking` accepts them.
  schema =
    module:
    let
      m = toModule module;
    in
    pkgs.runCommand "codegen-flatbuffers-schema-${sanitize m.name}"
      {
        passthru.isFlatbuffersSchema = true;
      }
      ''
        cd ${m.src}
        ${listFiles m}
        for f in "''${files[@]}"; do
          ${flatc} -b --schema ${moduleArgs m} ${includeArgs m} -o "$out/$(dirname "$f")" "$f"
        done
      '';

  # Check derivation that fails if any schema in the module doesn't compile.
  check =
    module:
    let
      m = toModule module;
    in
    pkgs.runCommand "codegen-flatbuffers-check-${sanitize m.name}" { } ''
      cd ${m.src}
      ${listFiles m}
      ${flatc} -b --schema ${moduleArgs m} ${includeArgs m} -o "$TMPDIR/bfbs" "''${files[@]}"
      touch "$out"
    '';

  # Generate code from a module, like `flatc --<lang> -o <out> ...`.
  #
  #   module   The module to generate from.
  #   plugins  List of language specs, usually from the presets in `plugins`
  #            (see ./plugins.nix). A raw spec is `{ out; args; }`.
  #   name     Name of the merged output derivation.
  #
  # Only the module's own files are generated, not its dependencies' (except
  # by the `ts` preset; see ./plugins.nix).
  generate =
    {
      module,
      plugins,
      name ? null,
    }:
    let
      m = toModule module;
      baseName = if name != null then name else "codegen-flatbuffers-generated-${sanitize m.name}";
      specs = map (
        p:
        if p ? out && p ? args then
          p
        else
          throw "codegen.flatbuffers.generate: each plugin needs `out` and `args` (out = ${p.out or "?"})"
      ) (lib.flatten plugins);
      # e.g. "go" for a spec whose first argument is "--go".
      label = p: sanitize (lib.removePrefix "--" (lib.head (p.args ++ [ "custom" ])));
      run =
        p:
        pkgs.runCommand
          "codegen-flatbuffers-gen${lib.removePrefix "codegen-flatbuffers-generated" baseName}-${label p}-${sanitize p.out}"
          { }
          ''
            dest="$out/"${lib.escapeShellArg p.out}
            mkdir -p "$dest"
            cd ${m.src}
            ${listFiles m}
            ${flatc} ${lib.escapeShellArgs p.args} ${moduleArgs m} ${includeArgs m} -o "$dest" "''${files[@]}"
          '';
    in
    common.mergeOutputs {
      tool = "flatbuffers";
      name = baseName;
      parts = map run specs;
      outs = map (p: p.out) specs;
    };

  # Check derivation that fails if `module` can't read data written with
  # `against`, using `flatc --conform` on each schema file that exists in both
  # (paired by path). `against` is a module, e.g. one from a flake input pinned
  # to your main branch, or binary schemas from `schema`.
  #
  # flatc checks wire compatibility: changed field types, removed or
  # reordered fields, and changed enum base types fail. Renames, deprecations,
  # removed enum values, and removed tables or files don't.
  breaking =
    { module, against }:
    let
      m = toModule module;
      againstSchema = against.isFlatbuffersSchema or false;
      a = if againstSchema then against else toModule against;
      # Shell expression for the previous version of schema file "$f".
      previous = if againstSchema then ''${a}/"''${f%.fbs}.bfbs"'' else ''${a.src}/"$f"'';
      conformIncludes = lib.optionalString (!againstSchema) (
        lib.concatMapStringsSep " " (p: "--conform-includes ${p}") (includeDirs a)
      );
    in
    pkgs.runCommand "codegen-flatbuffers-breaking-${sanitize m.name}" { } ''
      cd ${m.src}
      ${listFiles m}
      status=0
      for f in "''${files[@]}"; do
        if [ -f ${previous} ]; then
          if ! ${flatc} --conform ${previous} ${conformIncludes} ${moduleArgs m} ${includeArgs m} "$f"; then
            echo "codegen.flatbuffers.breaking: $f isn't compatible with the previous version" >&2
            status=1
          fi
        fi
      done
      if [ "$status" -ne 0 ]; then
        exit 1
      fi
      touch "$out"
    '';

  # Convert JSON data to a FlatBuffers binary, checked against a schema, like
  # `flatc -b schema.fbs data.json`. The output is a single file.
  #
  #   module    The module containing the schema.
  #   file      The schema file, relative to the module's `src`.
  #   json      The JSON file to convert.
  #   rootType  The root table, if the schema doesn't set `root_type` or you
  #             want another one.
  toBinary =
    {
      module,
      file,
      json,
      rootType ? null,
    }:
    let
      m = toModule module;
      stem = lib.removeSuffix ".json" (baseNameOf (toString json));
    in
    pkgs.runCommand "codegen-flatbuffers-${sanitize m.name}-${sanitize stem}.bin" { } ''
      cd ${m.src}
      ${flatc} -b ${moduleArgs m} ${includeArgs m} \
        ${lib.optionalString (rootType != null) "--root-type ${lib.escapeShellArg rootType}"} \
        -o "$TMPDIR/out" ${lib.escapeShellArg file} ${json}
      cp "$TMPDIR/out/"*.bin "$out"
    '';

  # Convert a FlatBuffers binary to JSON, like
  # `flatc -t --strict-json schema.fbs -- data.bin`. The output is a single
  # file. Takes the same arguments as `toBinary`, with `binary` in place of
  # `json`, plus `defaults` to write fields that have their default value.
  toJson =
    {
      module,
      file,
      binary,
      rootType ? null,
      defaults ? false,
    }:
    let
      m = toModule module;
      stem = lib.removeSuffix ".bin" (baseNameOf (toString binary));
    in
    pkgs.runCommand "codegen-flatbuffers-${sanitize m.name}-${sanitize stem}.json" { } ''
      cd ${m.src}
      ${flatc} -t --strict-json ${moduleArgs m} ${includeArgs m} \
        ${lib.optionalString defaults "--defaults-json"} \
        ${lib.optionalString (rootType != null) "--root-type ${lib.escapeShellArg rootType}"} \
        -o "$TMPDIR/out" ${lib.escapeShellArg file} -- ${binary}
      cp "$TMPDIR/out/"*.json "$out"
    '';

  # A program that copies the output of `generate` into the working tree; see
  # lib/common.nix at the repository root.
  syncApp = common.syncApp "flatbuffers";

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces.
  checkGenerated = common.checkGenerated "flatbuffers";

in
{
  inherit
    plugins
    module
    schema
    check
    generate
    breaking
    toBinary
    toJson
    syncApp
    checkGenerated
    ;
}
