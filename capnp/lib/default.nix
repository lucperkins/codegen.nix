# codegen.nix for Cap'n Proto: code generation with `capnp compile`,
# configured with Nix.
#
# Cap'n Proto has no config file. Projects usually script `capnp compile`
# instead (import paths, `--src-prefix`, one `-o` per language) in a Makefile
# or build.rs, with plugins installed by hand. Here a module is plain Nix, its
# imports are other modules pinned by your flake, and every plugin is a Nix
# package.
#
# `capnp compile -o<plugin>:<dir>` parses the schema into a
# CodeGeneratorRequest and pipes it to the plugin, running in <dir>. `generate`
# does the same with derivations: one compiles the request (see `request`),
# then one per plugin runs that plugin on it, so changing one plugin only
# reruns that plugin.
{
  pkgs,
  lib ? pkgs.lib,
  capnproto ? pkgs.capnproto,
}:

let
  packages = import ./packages.nix { inherit pkgs; };
  plugins = import ./plugins.nix {
    inherit
      pkgs
      lib
      packages
      capnproto
      ;
  };
  common = import ../../lib/common.nix { inherit pkgs lib; };
  inherit (common) sanitize depClosure;

  capnp = lib.getExe' capnproto "capnp";

  # Only copy .capnp files from local paths so that unrelated edits elsewhere
  # in the repo don't trigger rebuilds. Store paths are used as is.
  capnpSource =
    src:
    if builtins.isPath src then
      lib.fileset.toSource {
        root = src;
        fileset = lib.fileset.fileFilter (f: f.hasExt "capnp") src;
      }
    else
      src;

  isModule = x: builtins.isAttrs x && (x._type or null) == "codegen-capnp-module";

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

  # Arguments for `capnp compile` and `capnp eval`. The standard import paths
  # (/usr/include, /usr/local/include) are replaced by the module, its
  # dependencies, any extra paths, and Cap'n Proto's own schemas, so imports
  # such as "/capnp/c++.capnp" and "/capnp/schema.capnp" still resolve.
  importArgs =
    m: extra:
    let
      paths = lib.unique (
        [ m.src ] ++ map (d: d.src) (depClosure m) ++ extra ++ [ "${capnproto}/include" ]
      );
    in
    "--no-standard-import " + lib.concatMapStringsSep " " (p: "-I${p}") paths;

  # Shell snippet that sets `files` to the module's schema files, relative to
  # its `src`; the command runs from `src` so output names are relative too.
  listFiles =
    m:
    if m.files != null then
      "files=(${lib.escapeShellArgs m.files})"
    else
      ''
        mapfile -t files < <(find . -name '*.capnp' -type f -printf '%P\n' | LC_ALL=C sort)
        if [ "''${#files[@]}" -eq 0 ]; then
          echo "codegen.capnp: no .capnp files in ${m.name}" >&2
          exit 1
        fi
      '';

  # --- public API ----------------------------------------------------------

  # A Cap'n Proto module: a directory of schemas plus the modules it imports.
  #
  #   name   Identifier for the module (used in derivation names).
  #   src    Root directory of the .capnp files. It is an import path, so
  #          files in it can import each other as "/dir/file.capnp", and output
  #          paths are relative to it (`capnp compile --src-prefix`).
  #   deps   Other modules (or plain source trees) whose roots are import
  #          paths, replacing `-I` flags. Only `src`'s files are compiled.
  #   files  Files to compile, relative to `src`. Defaults to every .capnp
  #          file under `src`.
  module =
    {
      name,
      src,
      deps ? [ ],
      files ? null,
    }:
    {
      _type = "codegen-capnp-module";
      inherit name files;
      src = capnpSource src;
      deps = map toModule deps;
    };

  # The annotation schemas of the plugins with presets, as modules for `deps`.
  # `generate` adds a preset's import path itself, so these are only needed
  # by `check` and `eval`, or by plugins that aren't presets.
  schemas = {
    rust = module {
      name = "capnproto-rust";
      src = "${pkgs.capnproto-rust}/include";
    };
    java = module {
      name = "capnproto-java";
      src = "${pkgs.capnproto-java}/include";
    };
    go = module {
      name = "go-capnp";
      src = "${packages.capnpc-go}/include";
    };
  };

  # Compile a module into a CodeGeneratorRequest, the binary message (defined
  # in /capnp/schema.capnp) that `capnp compile -o-` writes and every plugin
  # reads on stdin. It's Cap'n Proto's equivalent of a buf image. The output
  # is a single file.
  #
  #   importPaths  Extra import paths, e.g. a plugin's annotation schemas.
  request =
    {
      module,
      importPaths ? [ ],
    }:
    let
      m = toModule module;
    in
    pkgs.runCommand "codegen-capnp-request-${sanitize m.name}.bin" { } ''
      cd ${m.src}
      ${listFiles m}
      ${capnp} compile ${importArgs m importPaths} -o- "''${files[@]}" > "$out"
    '';

  # Check derivation that fails if any schema in the module doesn't compile.
  check =
    module:
    let
      m = toModule module;
    in
    pkgs.runCommand "codegen-capnp-check-${sanitize m.name}" { } ''
      cd ${m.src}
      ${listFiles m}
      ${capnp} compile ${importArgs m [ ]} -o- "''${files[@]}" > /dev/null
      touch "$out"
    '';

  # Generate code from a module, like `capnp compile -o<plugin>:<out> ...`.
  #
  #   module   The module to generate from.
  #   plugins  List of plugin specs, usually from the presets in `plugins`
  #            (see ./plugins.nix). A raw spec has `out` plus:
  #              package      a derivation providing the plugin binary
  #                           (picked with lib.getExe, or set `bin`)
  #              args         extra arguments for the binary; `capnp compile`
  #                           can't pass these, but codegen.nix runs the plugin
  #                           itself
  #              importPaths  directories added to the import path, such as
  #                           the plugin's annotation schemas
  #   name     Name of the merged output derivation.
  #
  # Only the module's own files are generated, not its dependencies'.
  generate =
    {
      module,
      plugins,
      name ? null,
    }:
    let
      m = toModule module;
      baseName = if name != null then name else "codegen-capnp-generated-${sanitize m.name}";
      specs = map (
        p:
        if p ? package || p ? bin then
          p
        else
          throw "codegen.capnp.generate: each plugin needs `package` or `bin` (out = ${p.out or "?"})"
      ) (lib.flatten plugins);
      req = request {
        module = m;
        importPaths = lib.concatMap (p: p.importPaths or [ ]) specs;
      };
      bin = p: p.bin or (lib.getExe p.package);
      runPlugin =
        p:
        pkgs.runCommand
          "codegen-capnp-gen${lib.removePrefix "codegen-capnp-generated" baseName}-${baseNameOf (bin p)}-${sanitize p.out}"
          { }
          ''
            dest="$out/"${lib.escapeShellArg p.out}
            # Some plugins (capnp-es) write to an absolute path when a schema's
            # directory doesn't exist yet, so create them all up front.
            cd ${m.src}
            ${listFiles m}
            for f in "''${files[@]}"; do mkdir -p "$dest/$(dirname "$f")"; done
            cd "$dest"
            ${bin p} ${lib.escapeShellArgs (p.args or [ ])} < ${req}
            find . -mindepth 1 -type d -empty -delete
          '';
    in
    common.mergeOutputs {
      tool = "capnp";
      name = baseName;
      parts = map runPlugin specs;
      outs = map (p: p.out) specs;
      passthru.request = req;
    };

  # Evaluate a constant from a schema file, like `capnp eval`. Useful for
  # keeping data (configuration, fixtures) in schemas and checking it against
  # their types. The output is a single file.
  #
  #   module  The module containing the file.
  #   file    The schema file, relative to the module's `src`.
  #   name    The constant's name, e.g. "defaultConfig" or "foo.bar".
  #   format  json | text | binary | packed | flat | flat-packed | canonical
  eval =
    {
      module,
      file,
      name,
      format ? "json",
    }:
    let
      m = toModule module;
      ext =
        {
          json = "json";
          text = "txt";
        }
        .${format} or "bin";
    in
    pkgs.runCommand "codegen-capnp-eval-${sanitize m.name}-${sanitize name}.${ext}" { } ''
      cd ${m.src}
      ${capnp} eval ${importArgs m [ ]} -o${format} ${lib.escapeShellArg file} ${lib.escapeShellArg name} > "$out"
    '';

  # A program that copies the output of `generate` into the working tree; see
  # lib/common.nix at the repository root.
  syncApp = common.syncApp "capnp";

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces.
  checkGenerated = common.checkGenerated "capnp";

in
{
  inherit
    packages
    plugins
    schemas
    module
    request
    check
    generate
    eval
    syncApp
    checkGenerated
    ;
}
