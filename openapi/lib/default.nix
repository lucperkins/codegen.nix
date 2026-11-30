# codegen.nix for OpenAPI: code generation, linting, and breaking-change
# detection for OpenAPI specs, configured with Nix.
#
# Each tool's config file (openapi-generator config, oapi-codegen.yaml,
# .spectral.yaml, and so on) is written from Nix inside the build sandbox, so
# none of them live in your repo. Specs can span several files with relative
# `$ref`s; `generate` bundles them into one document first, so every generator
# sees the same input.
{
  pkgs,
  lib ? pkgs.lib,
  vacuum ? pkgs.vacuum-go,
  oasdiff ? pkgs.oasdiff,
}:

let
  packages = import ./packages { inherit pkgs; };
  plugins = import ./plugins.nix { inherit pkgs lib packages; };
  common = import ../../lib/common.nix { inherit pkgs lib; };
  inherit (common) sanitize;

  isSpecFile =
    name:
    lib.any (ext: lib.hasSuffix ext name) [
      ".yaml"
      ".yml"
      ".json"
    ];

  isSpec = x: builtins.isAttrs x && (x._type or null) == "codegen-openapi-spec";

  # Accept a spec, or anything usable as `spec`'s `src`.
  toSpec =
    x:
    if isSpec x then
      x
    else
      spec {
        name = if builtins.isPath x then baseNameOf x else (x.name or (baseNameOf (toString x)));
        src = x;
      };

  vacuumEnv = ''
    export HOME="$TMPDIR"
  '';

  # --- public API ----------------------------------------------------------

  # An OpenAPI spec (3.0 or 3.1, YAML or JSON).
  #
  #   name   Identifier for the spec (used in derivation names).
  #   src    A spec file, or a directory holding the entry file and the files
  #          it references with relative `$ref`s.
  #   entry  The entry file, relative to `src`, when `src` is a directory.
  #          Defaults to "openapi.yaml".
  spec =
    {
      name,
      src,
      entry ? null,
    }:
    let
      srcIsFile =
        if builtins.isPath src then builtins.readFileType src == "regular" else isSpecFile (toString src);
      dir =
        if builtins.isPath src then
          lib.fileset.toSource {
            root = if srcIsFile then dirOf src else src;
            fileset = if srcIsFile then src else lib.fileset.fileFilter (f: isSpecFile f.name) src;
          }
        else if srcIsFile then
          dirOf src
        else
          src;
    in
    {
      _type = "codegen-openapi-spec";
      inherit name;
      src = dir;
      entry =
        if srcIsFile then
          baseNameOf src
        else if entry != null then
          entry
        else
          "openapi.yaml";
    };

  # Bundle a spec and the files it references into a single document, with
  # vacuum. The output is a single file.
  #
  #   composed  Move each referenced file into `components` and point the
  #             references there (`vacuum bundle --composed`), so generators
  #             give its schemas proper names. Otherwise they're inlined.
  #   format    yaml | json
  bundle =
    {
      spec,
      composed ? true,
      format ? "yaml",
    }:
    let
      s = toSpec spec;
    in
    pkgs.runCommand "codegen-openapi-bundle-${sanitize s.name}.${format}"
      { nativeBuildInputs = [ vacuum ]; }
      ''
        ${vacuumEnv}
        cd ${s.src}
        vacuum bundle --no-style ${lib.optionalString composed "--composed"} --format ${format} \
          ${lib.escapeShellArg s.entry} "$out"
      '';

  # Check derivation that fails unless the spec is a valid OpenAPI document,
  # with openapi-generator's validator (swagger-parser).
  validate =
    spec:
    let
      s = toSpec spec;
    in
    pkgs.runCommand "codegen-openapi-validate-${sanitize s.name}"
      { nativeBuildInputs = [ pkgs.openapi-generator-cli ]; }
      ''
        export HOME="$TMPDIR"
        openapi-generator-cli validate -i ${s.src}/${lib.escapeShellArg s.entry}
        touch "$out"
      '';

  # Check derivation running vacuum's linter, which understands Spectral
  # rulesets.
  #
  #   ruleset       A vacuum or Spectral ruleset written as Nix, replacing
  #                 .spectral.yaml, e.g.
  #                   { extends = [ [ "spectral:oas" "recommended" ] ];
  #                     rules = { operation-tag-defined = "off"; }; }
  #                 Rule IDs and values are passed as written. Defaults to
  #                 vacuum's recommended rules.
  #   failSeverity  Lowest severity that fails the check: error, warn, info,
  #                 or hint.
  #   hardMode      Turn on every built-in rule, including OWASP's.
  lint =
    {
      spec,
      ruleset ? null,
      failSeverity ? "error",
      hardMode ? false,
    }:
    let
      s = toSpec spec;
    in
    pkgs.runCommand "codegen-openapi-lint-${sanitize s.name}" { nativeBuildInputs = [ vacuum ]; } ''
      ${vacuumEnv}
      cd ${s.src}
      vacuum lint --no-style --no-banner --details --no-clip \
        --fail-severity ${lib.escapeShellArg failSeverity} \
        ${lib.optionalString hardMode "--hard-mode"} \
        ${
          lib.optionalString (
            ruleset != null
          ) "--ruleset ${pkgs.writeText "ruleset.json" (builtins.toJSON ruleset)}"
        } \
        ${lib.escapeShellArg s.entry}
      touch "$out"
    '';

  # Check derivation that fails if `spec` breaks clients of `against`, with
  # oasdiff. `against` is a spec, e.g. one from a flake input pinned to your
  # main branch.
  #
  #   failOn  Lowest level that fails the check: ERR (breaking) or WARN
  #           (possibly breaking).
  breaking =
    {
      spec,
      against,
      failOn ? "ERR",
    }:
    let
      s = toSpec spec;
      a = toSpec against;
    in
    pkgs.runCommand "codegen-openapi-breaking-${sanitize s.name}" { nativeBuildInputs = [ oasdiff ]; }
      ''
        oasdiff breaking --fail-on ${lib.escapeShellArg failOn} \
          ${a.src}/${lib.escapeShellArg a.entry} ${s.src}/${lib.escapeShellArg s.entry}
        touch "$out"
      '';

  # The changes from `against` to `spec`, with oasdiff. The output is a single
  # file.
  #
  #   format  markdown | text | json | yaml | html
  changelog =
    {
      spec,
      against,
      format ? "markdown",
    }:
    let
      s = toSpec spec;
      a = toSpec against;
      ext =
        {
          markdown = "md";
          text = "txt";
        }
        .${format} or format;
    in
    pkgs.runCommand "codegen-openapi-changelog-${sanitize s.name}.${ext}"
      { nativeBuildInputs = [ oasdiff ]; }
      ''
        oasdiff changelog --format ${lib.escapeShellArg format} \
          ${a.src}/${lib.escapeShellArg a.entry} ${s.src}/${lib.escapeShellArg s.entry} > "$out"
      '';

  # Generate code from a spec. Each generator runs in its own derivation on
  # the spec's composed bundle (see `bundle`), so changing one only reruns
  # that one.
  #
  #   spec        The spec to generate from.
  #   generators  List of generator specs, usually from the presets in
  #               `plugins` (see ./plugins.nix). A raw spec is
  #               { out; script; packages ? [ ]; name ? "custom"; }, where
  #               `script` turns "$spec" into files under "$dest".
  #   name        Name of the merged output derivation.
  generate =
    {
      spec,
      generators,
      name ? null,
    }:
    let
      s = toSpec spec;
      baseName = if name != null then name else "codegen-openapi-generated-${sanitize s.name}";
      bundled = bundle { spec = s; };
      specs = map (
        g:
        if g ? script && g ? out then
          g
        else
          throw "codegen.openapi.generate: each generator needs `out` and `script` (out = ${g.out or "?"})"
      ) (lib.flatten generators);
      run =
        g:
        pkgs.runCommand
          "codegen-openapi-gen${lib.removePrefix "codegen-openapi-generated" baseName}-${g.name or "custom"}-${sanitize g.out}"
          { nativeBuildInputs = g.packages or [ ]; }
          ''
            export HOME="$TMPDIR"
            spec=${bundled}
            dest="$out/"${lib.escapeShellArg g.out}
            mkdir -p "$dest"
            cd "$TMPDIR"
            ${g.script}
          '';
    in
    common.mergeOutputs {
      tool = "openapi";
      name = baseName;
      parts = map run specs;
      outs = map (g: g.out) specs;
      passthru.bundle = bundled;
    };

  # A program that copies the output of `generate` into the working tree; see
  # lib/common.nix at the repository root.
  syncApp = common.syncApp "openapi";

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces.
  checkGenerated = common.checkGenerated "openapi";

in
{
  inherit
    packages
    plugins
    spec
    bundle
    validate
    lint
    breaking
    changelog
    generate
    syncApp
    checkGenerated
    ;
}
