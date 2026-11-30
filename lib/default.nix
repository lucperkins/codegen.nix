# nuf: buf, configured with Nix.
#
# Every function here turns Nix values into the equivalent buf v2 configuration
# *inside the build sandbox*, so no buf.yaml, buf.gen.yaml, or buf.lock ever
# lives in your repository. Dependencies are other nuf modules (or plain source
# trees) pinned by your flake inputs rather than by the Buf Schema Registry.
{
  pkgs,
  lib ? pkgs.lib,
  buf ? pkgs.buf,
  protoc ? pkgs.protobuf,
}:

let
  # protoc plugins that aren't in Nixpkgs, and presets for every plugin.
  packages = import ./packages { inherit pkgs; };
  plugins = import ./plugins.nix { inherit pkgs lib packages; };

  # --- helpers -------------------------------------------------------------

  camelToSnake =
    s:
    lib.concatMapStrings (c: if lib.toLower c != c then "_" + lib.toLower c else c) (
      lib.stringToCharacters s
    );

  # Rename the attribute names of a set from camelCase to buf's snake_case,
  # recursing into nested sets and lists. Values (rule IDs, paths, options) are
  # never touched.
  snakeKeys =
    v:
    if builtins.isAttrs v then
      lib.mapAttrs' (n: x: lib.nameValuePair (camelToSnake n) (snakeKeys x)) v
    else if builtins.isList v then
      map snakeKeys v
    else
      v;

  # Lint/breaking config: only top-level keys are renamed, because the keys of
  # `ignoreOnly` are rule IDs such as FIELD_LOWER_SNAKE_CASE.
  snakeTopKeys = lib.mapAttrs' (n: x: lib.nameValuePair (camelToSnake n) x);

  json = builtins.toJSON;

  # A path inside the generated workspace that is safe for any module name.
  sanitize = lib.replaceStrings [ "/" ":" "@" " " ] [ "_" "_" "_" "_" ];

  # Only copy .proto files from local paths so that unrelated edits elsewhere in
  # the repo don't trigger rebuilds. Store paths (e.g. flake inputs) are used as is.
  protoSource =
    src:
    if builtins.isPath src then
      lib.fileset.toSource {
        root = src;
        fileset = lib.fileset.fileFilter (f: f.hasExt "proto") src;
      }
    else
      src;

  isModule = x: builtins.isAttrs x && (x._type or null) == "nuf-module";

  # Accept a nuf module, or anything usable as a source tree, as a dependency.
  toModule =
    x:
    if isModule x then
      x
    else
      module {
        name = if builtins.isPath x then baseNameOf x else (x.name or (baseNameOf (toString x)));
        src = x;
      };

  # Transitive dependencies of a module, deduplicated by name.
  depClosure =
    m:
    map (x: x.mod) (
      builtins.genericClosure {
        startSet = map (d: {
          key = d.name;
          mod = d;
        }) m.deps;
        operator =
          x:
          map (d: {
            key = d.name;
            mod = d;
          }) x.mod.deps;
      }
    );

  mainPath = m: sanitize m.name;
  depPath = d: "_deps/${sanitize d.name}";

  bufEnv = ''
    export HOME="$TMPDIR"
    export BUF_CACHE_DIR="$TMPDIR/buf-cache"
  '';

  # A Buf check plugin (custom lint and breaking rules), as a buf.yaml or
  # buf.policy.yaml `plugins` entry. Plugin options are passed as written.
  checkPluginEntry =
    p:
    let
      bin =
        p.bin or (
          if p ? package then
            lib.getExe p.package
          else
            throw "nuf: each check plugin needs `package` or `bin`; remote BSR plugins aren't supported because they can't be pinned"
        );
      args = p.args or [ ];
    in
    {
      plugin = if args == [ ] then bin else [ bin ] ++ args;
    }
    // lib.optionalAttrs (p.options or { } != { }) { inherit (p) options; };

  # Lay out a module and its dependency closure as a buf v2 workspace, with a
  # buf.yaml generated from Nix. JSON is valid YAML, so we write JSON.
  workspace =
    m:
    let
      deps = depClosure m;
      # buf v2 resolves `excludes` and lint/breaking `ignore` paths against
      # the workspace root, but users write them relative to the module's
      # `src`, so prefix them with the module's directory in the workspace.
      under = path: p: if p == "." || p == "" then path else "${path}/${lib.removePrefix "./" p}";
      checkConfig =
        path: cfg:
        let
          c = snakeTopKeys cfg;
        in
        c
        // lib.optionalAttrs (c ? ignore) { ignore = map (under path) c.ignore; }
        // lib.optionalAttrs (c ? ignore_only) {
          ignore_only = lib.mapAttrs (_: map (under path)) c.ignore_only;
        };
      moduleEntry =
        path: mod:
        {
          inherit path;
        }
        // lib.optionalAttrs (mod.bsrName != null) { name = mod.bsrName; }
        // lib.optionalAttrs (mod.includes != [ ]) { includes = map (under path) mod.includes; }
        // lib.optionalAttrs (mod.excludes != [ ]) { excludes = map (under path) mod.excludes; };

      # Policies are written as buf.policy.yaml files inside the workspace.
      policyPath = i: "_policies/policy-${toString i}.yaml";
      policyFile =
        p:
        {
          version = "v2";
        }
        // lib.optionalAttrs (p.name or null != null) { inherit (p) name; }
        // lib.optionalAttrs (p.lint or { } != { }) { lint = snakeTopKeys p.lint; }
        // lib.optionalAttrs (p.breaking or { } != { }) { breaking = snakeTopKeys p.breaking; }
        // lib.optionalAttrs (p.plugins or [ ] != [ ]) { plugins = map checkPluginEntry p.plugins; };
      # Unlike module-level `ignore` paths, buf (as of 1.75) resolves policy
      # `ignore` and `ignore_only` paths against the module, despite its docs
      # saying the workspace root, so they're passed through unchanged.
      policyEntry =
        i: p:
        snakeTopKeys (
          lib.filterAttrs (
            n: _:
            lib.elem n [
              "ignore"
              "ignoreOnly"
            ]
          ) p
        )
        // {
          policy = policyPath i;
        };

      config = {
        version = "v2";
        modules = [
          (
            moduleEntry (mainPath m) m
            // lib.optionalAttrs (m.lint != { }) { lint = checkConfig (mainPath m) m.lint; }
            // lib.optionalAttrs (m.breaking != { }) { breaking = checkConfig (mainPath m) m.breaking; }
          )
        ]
        ++ map (d: moduleEntry (depPath d) d) deps;
      }
      // lib.optionalAttrs (m.plugins != [ ]) { plugins = map checkPluginEntry m.plugins; }
      // lib.optionalAttrs (m.policies != [ ]) { policies = lib.imap0 policyEntry m.policies; };
    in
    pkgs.runCommand "nuf-workspace-${sanitize m.name}"
      {
        passAsFile = [ "config" ];
        config = json config;
      }
      ''
        mkdir -p "$out/_deps" "$out/_policies"
        cp -rL --no-preserve=mode ${m.src} "$out/${mainPath m}"
        ${lib.concatMapStrings (d: ''
          cp -rL --no-preserve=mode ${d.src} "$out/${depPath d}"
        '') deps}
        ${lib.concatImapStrings (i: p: ''
          cp ${pkgs.writeText "buf.policy.yaml" (json (policyFile p))} "$out/${policyPath (i - 1)}"
        '') m.policies}
        cp "$configPath" "$out/buf.yaml"
      '';

  # Run a buf command against a module's workspace as a check derivation.
  bufCheck =
    name: m: command:
    pkgs.runCommand name { nativeBuildInputs = [ buf ]; } ''
      ${bufEnv}
      cd ${workspace m}
      ${command}
      touch "$out"
    '';

  # --- public API ----------------------------------------------------------

  # A Protobuf module: the replacement for one `modules` entry in buf.yaml.
  #
  #   name      Identifier for the module (used in paths and derivation names).
  #   src       Root directory of the .proto files; import paths are relative to it.
  #   deps      Other modules (or plain source trees) this module imports from.
  #             Replaces both `deps` and buf.lock; see also `fetchBsr`.
  #   bsrName   The module's BSR name, e.g. "buf.build/acme/weather" (buf.yaml's
  #             module `name`). Managed mode's `module` rules match on it.
  #   includes  Directories under `src` to limit the module to, relative to `src`.
  #   excludes  Directories under `src` to leave out, relative to `src`.
  #   lint      buf lint config in camelCase: { use, except, ignore, ignoreOnly,
  #             enumZeroValueSuffix, serviceSuffix, ... }. Paths in `ignore`
  #             and `ignoreOnly` are relative to `src`.
  #   breaking  buf breaking config in camelCase: { use, except, ignore, ... }
  #   plugins   Buf check plugins providing custom lint and breaking rules:
  #               [ { package = pkgs.buf-plugin-foo;   # or `bin`, e.g. a .wasm
  #                   args = [ ];                       # optional
  #                   options = { foo_suffix = "_x"; }; # passed as written
  #                 } ]
  #             Their rules go in `lint.use` or `breaking.use` as usual.
  #   policies  buf.policy.yaml files, written as Nix:
  #               [ { name = "buf.build/acme/policy"; # optional
  #                   lint = { ... }; breaking = { ... }; plugins = [ ... ];
  #                   ignore = [ ... ]; ignoreOnly = { ... }; # relative to `src`
  #                 } ]
  #
  # buf.yaml's top-level `lint` and `breaking` are covered by each module's own
  # settings, since a nuf module is its own workspace, and top-level `deps` by
  # `deps`. Remote BSR check plugins and policies aren't supported: they're
  # fetched when buf runs, so they can't be pinned.
  module =
    {
      name,
      src,
      deps ? [ ],
      bsrName ? null,
      includes ? [ ],
      excludes ? [ ],
      lint ? { },
      breaking ? { },
      plugins ? [ ],
      policies ? [ ],
    }:
    {
      _type = "nuf-module";
      inherit
        name
        bsrName
        includes
        excludes
        lint
        breaking
        plugins
        policies
        ;
      src = protoSource src;
      deps = map toModule deps;
    };

  # A module fetched from the Buf Schema Registry: the replacement for a
  # buf.yaml `deps` entry plus its buf.lock pin. `commit` plays the role of the
  # commit recorded in buf.lock, and `hash` the role of its digest; start with
  # `hash = lib.fakeHash;` and copy the real hash from the error.
  #
  #   module   BSR module reference, e.g. "buf.build/googleapis/googleapis".
  #   commit   BSR commit ID (from `buf registry module commit list`). A label
  #            such as "main" works too, but moves, which breaks the hash.
  #   hash     Hash of the exported .proto files.
  #   deps     The module's own dependencies, which aren't fetched for you.
  #
  # Any other `module` argument (name, bsrName, excludes, ...) is passed on.
  # `bsrName` defaults to `module`, so managed mode's `module` rules match it.
  # Only public modules can be fetched, since the build has no BUF_TOKEN.
  # (The argument is read as `args.module` so it doesn't shadow `module`.)
  fetchBsr =
    { commit, hash, ... }@args:
    let
      ref = args.module;
      src =
        pkgs.runCommand "bsr-${baseNameOf ref}-${commit}"
          {
            nativeBuildInputs = [ buf ];
            SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
            outputHashMode = "recursive";
            outputHashAlgo = "sha256";
            outputHash = hash;
          }
          ''
            ${bufEnv}
            buf export ${lib.escapeShellArg "${ref}:${commit}"} --exclude-imports -o "$out"
          '';
    in
    module (
      {
        name = ref;
        bsrName = ref;
      }
      // removeAttrs args [
        "module"
        "commit"
        "hash"
      ]
      // {
        inherit src;
      }
    )
    // {
      bsr = { inherit ref commit; };
    };

  # Compile a module into a buf image (a superset of a FileDescriptorSet), like
  # `buf build`. The output is a single file.
  image =
    {
      module,
      format ? "binpb", # binpb | json | txtpb
      excludeImports ? false,
      excludeSourceInfo ? false,
    }:
    let
      m = toModule module;
    in
    pkgs.runCommand "nuf-image-${sanitize m.name}.${format}" { nativeBuildInputs = [ buf ]; } ''
      ${bufEnv}
      cd ${workspace m}
      buf build ${mainPath m} \
        ${lib.optionalString excludeImports "--exclude-imports"} \
        ${lib.optionalString excludeSourceInfo "--exclude-source-info"} \
        -o "$out#format=${format}"
    '';

  # Generate code from a module, like `buf generate`. Replaces buf.gen.yaml.
  #
  #   plugins   List of plugin specs, usually from the presets in `plugins`
  #             (see ./plugins.nix); nested lists are flattened. A raw spec
  #             has `out` plus one of:
  #               package        a derivation providing the protoc-gen-* binary
  #                              (binary picked with lib.getExe, or set `bin`)
  #               protocBuiltin  a plugin built into protoc, e.g. "python"
  #             and optionally: opt (string or list), strategy, includeImports,
  #             includeWkt, types, excludeTypes.
  #   managed   buf managed mode in camelCase, e.g.
  #               { enabled = true;
  #                 override = [ { fileOption = "go_package_prefix";
  #                                value = "example.com/gen/go"; } ]; }
  #             Only attribute names are converted to snake_case; values such
  #             as "go_package_prefix" stay exactly as buf spells them.
  #
  # Each plugin runs in its own derivation, so editing one plugin doesn't rerun
  # the others; they're available as `passthru.plugins`. The result merges
  # them into a directory containing every plugin's `out`. Use `syncApp` to
  # copy it into your working tree, and `checkGenerated` to verify it in CI.
  generate =
    {
      module,
      plugins,
      managed ? null,
      name ? null,
    }:
    let
      m = toModule module;
      specs = lib.flatten plugins;
      pluginEntry =
        p:
        let
          extra = removeAttrs p [
            "package"
            "bin"
            "protocBuiltin"
          ];
          source =
            if p ? package then
              { local = p.bin or (lib.getExe p.package); }
            else if p ? protocBuiltin then
              {
                protoc_builtin = p.protocBuiltin;
                protoc_path = lib.getExe' protoc "protoc";
              }
            else
              throw "nuf.generate: each plugin needs either `package` or `protocBuiltin` (out = ${p.out or "?"})";
        in
        source // snakeKeys extra;
      templateFor =
        entries:
        {
          version = "v2";
          plugins = entries;
        }
        // lib.optionalAttrs (managed != null) { managed = snakeKeys managed; };

      # A readable, store-path-safe label for a plugin, e.g.
      # "protoc-gen-go-services_go_gen".
      label =
        p:
        let
          plugin =
            if p ? protocBuiltin then
              "protoc-${p.protocBuiltin}"
            else
              baseNameOf (p.bin or (lib.getExe p.package));
        in
        "${plugin}-${sanitize p.out}";

      # One derivation per plugin, so changing one plugin (or its options)
      # only reruns that plugin.
      runPlugin =
        p:
        pkgs.runCommand "nuf-gen-${sanitize m.name}-${label p}"
          {
            nativeBuildInputs = [ buf ];
            passAsFile = [ "template" ];
            template = json (templateFor [ (pluginEntry p) ]);
          }
          ''
            ${bufEnv}
            # buf only reads --template as a file when it has a known extension.
            cp "$templatePath" "$TMPDIR/buf.gen.json"
            cd ${workspace m}
            buf generate ${mainPath m} --template "$TMPDIR/buf.gen.json" -o "$out"
            mkdir -p "$out"
          '';
      perPlugin = map runPlugin specs;
    in
    # Merge the plugins' outputs, failing if two plugins write the same file.
    pkgs.runCommand (if name != null then name else "nuf-generated-${sanitize m.name}")
      {
        passthru = {
          outs = lib.unique (map (p: p.out) specs);
          plugins = perPlugin;
          template = templateFor (map pluginEntry specs);
        };
      }
      ''
        mkdir -p "$out"
        for dir in ${lib.escapeShellArgs perPlugin}; do
          (cd "$dir" && find . -type f) | while read -r file; do
            if [ -e "$out/$file" ]; then
              echo "nuf.generate: more than one plugin wrote ''${file#./}" >&2
              exit 1
            fi
          done || exit 1
          cp -R --no-preserve=mode "$dir/." "$out/"
        done
      '';

  # Check derivation running `buf lint` with the module's `lint` config.
  lint =
    module:
    let
      m = toModule module;
    in
    bufCheck "nuf-lint-${sanitize m.name}" m "buf lint ${mainPath m}";

  # Check derivation running `buf breaking` against a previous version of the
  # module. `against` is a nuf module (e.g. built from a flake input pinned to
  # your main branch) or an image produced by `image`.
  breaking =
    { module, against }:
    let
      m = toModule module;
      againstImage =
        if isModule against || builtins.isPath against then image { module = against; } else against;
    in
    bufCheck "nuf-breaking-${sanitize m.name}" m ''
      buf breaking ${mainPath m} --against "${againstImage}#format=binpb" --exclude-imports
    '';

  # Check derivation that fails if any file in the module isn't `buf format`ted.
  formatCheck =
    module:
    let
      m = toModule module;
    in
    bufCheck "nuf-format-${sanitize m.name}" m "buf format --diff --exit-code ${mainPath m}";

  # A program that formats .proto files in place. Paths are relative to the
  # flake's root, which is the git root plus `subdir` (set `subdir` when the
  # flake lives in a subdirectory of its repo).
  formatApp =
    {
      paths ? [ "." ],
      subdir ? "",
    }:
    pkgs.writeShellApplication {
      name = "nuf-format";
      runtimeInputs = [
        buf
        pkgs.git
      ];
      text = ''
        root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"${
          lib.optionalString (subdir != "") "/${subdir}"
        }
        cd "$root"
        if [ "$#" -gt 0 ]; then
          targets=("$@")
        else
          targets=(${lib.escapeShellArgs paths})
        fi
        for t in "''${targets[@]}"; do
          buf format --write "$t"
        done
      '';
    };

  # A program that copies the output of `generate` into the working tree,
  # replacing each plugin's `out` directory (unless `clean = false`). Each `out`
  # is relative to the git root plus `subdir` (set `subdir` when the flake lives
  # in a subdirectory of its repo).
  syncApp =
    {
      generated,
      clean ? true,
      subdir ? "",
    }:
    pkgs.writeShellApplication {
      name = "nuf-sync";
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
          echo "nuf: wrote ${out}"
        '') generated.outs}
      '';
    };

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces. The CI equivalent of
  # `buf generate && git diff --exit-code`.
  checkGenerated =
    { generated, src }:
    pkgs.runCommand "nuf-check-generated" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
      status=0
      ${lib.concatMapStrings (out: ''
        if ! diff -ruN ${src}/${out} ${generated}/${out}; then
          status=1
        fi
      '') generated.outs}
      if [ "$status" -ne 0 ]; then
        echo "nuf: generated code is out of date; run the sync app and commit the result" >&2
        exit 1
      fi
      touch "$out"
    '';

in
{
  inherit
    packages
    plugins
    module
    fetchBsr
    image
    generate
    lint
    breaking
    formatCheck
    formatApp
    syncApp
    checkGenerated
    workspace
    ;
}
