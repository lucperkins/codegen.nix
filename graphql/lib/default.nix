# codegen.nix for GraphQL: code generation, operation validation, and
# breaking-change detection, configured with Nix.
#
# Each tool's config file (codegen.ts, genqlient.yaml, the ariadne-codegen
# section of pyproject.toml, and so on) is written from Nix inside the build
# sandbox, so none of them live in your repo. Schema and operation files are
# plain GraphQL; a schema can span several files.
{
  pkgs,
  lib ? pkgs.lib,
}:

let
  packages = import ./packages { inherit pkgs; };
  plugins = import ./plugins.nix { inherit pkgs lib packages; };
  common = import ../../lib/common.nix { inherit pkgs lib; };
  inherit (common) sanitize;
  inspector = packages.graphql-inspector;

  isGraphqlFile =
    name:
    lib.any (ext: lib.hasSuffix ext name) [
      ".graphql"
      ".graphqls"
      ".gql"
    ];

  # A file, or a directory reduced to its GraphQL files.
  graphqlSource =
    src:
    if builtins.isPath src then
      if builtins.readFileType src == "regular" then
        lib.fileset.toSource {
          root = dirOf src;
          fileset = src;
        }
      else
        lib.fileset.toSource {
          root = src;
          fileset = lib.fileset.fileFilter (f: isGraphqlFile f.name) src;
        }
    else
      src;

  # Shell snippet that sets `files` to the GraphQL files under the current
  # directory, sorted.
  listFiles = what: name: ''
    mapfile -t files < <(find . \( -name '*.graphql' -o -name '*.graphqls' -o -name '*.gql' \) \
      -type f -printf '%P\n' | LC_ALL=C sort)
    if [ "''${#files[@]}" -eq 0 ]; then
      echo "codegen.graphql: no GraphQL files in ${what} ${name}" >&2
      exit 1
    fi
  '';

  isSchema = x: builtins.isAttrs x && (x._type or null) == "codegen-graphql-schema";
  isDocuments = x: builtins.isAttrs x && (x._type or null) == "codegen-graphql-documents";

  nameOf = x: if builtins.isPath x then baseNameOf x else (x.name or (baseNameOf (toString x)));

  # Accept a schema, or anything usable as `schema`'s `src`.
  toSchema =
    x:
    if isSchema x then
      x
    else
      schema {
        name = nameOf x;
        src = x;
      };
  toDocuments =
    x:
    if isDocuments x then
      x
    else
      documents {
        name = nameOf x;
        src = x;
      };

  # --- public API ----------------------------------------------------------

  # A GraphQL schema, in SDL.
  #
  #   name  Identifier for the schema (used in derivation names).
  #   src   A schema file, or a directory of them (.graphql, .graphqls, or
  #         .gql), which are combined in path order. A schema from a server
  #         you don't control can be fetched once and committed, or come from
  #         a flake input.
  #
  # Its `sdl` attribute is the combined schema as a single file, which is what
  # every tool here reads.
  schema =
    { name, src }:
    let
      source = graphqlSource src;
    in
    {
      _type = "codegen-graphql-schema";
      inherit name;
      src = source;
      sdl = pkgs.runCommand "codegen-graphql-schema-${sanitize name}.graphql" { } ''
        cd ${source}
        ${listFiles "schema" name}
        for f in "''${files[@]}"; do
          cat "$f"
          echo
        done > "$out"
      '';
    };

  # A directory of GraphQL operations and fragments (.graphql or .gql files),
  # for client generators and `validate`.
  #
  #   name  Identifier for the operations (used in derivation names).
  #   src   An operation file, or a directory of them.
  documents =
    { name, src }:
    {
      _type = "codegen-graphql-documents";
      inherit name;
      src = graphqlSource src;
    };

  # Check derivation that fails unless the schema is valid: it parses, every
  # type it references is defined, and so on.
  check =
    schema:
    let
      s = toSchema schema;
    in
    pkgs.runCommand "codegen-graphql-check-${sanitize s.name}" { nativeBuildInputs = [ inspector ]; } ''
      export HOME="$TMPDIR"
      graphql-inspector introspect ${s.sdl} --write "$TMPDIR/schema.json" > /dev/null
      touch "$out"
    '';

  # The schema as a single file: an introspection result (json), as some
  # clients and tools want, or printed SDL with types sorted by name
  # (graphql). The output is a single file.
  introspect =
    {
      schema,
      format ? "json",
    }:
    let
      s = toSchema schema;
    in
    pkgs.runCommand "codegen-graphql-introspect-${sanitize s.name}.${format}"
      { nativeBuildInputs = [ inspector ]; }
      ''
        export HOME="$TMPDIR"
        graphql-inspector introspect ${s.sdl} --write "$TMPDIR/schema.${format}" > /dev/null
        cp "$TMPDIR/schema.${format}" "$out"
      '';

  # Check derivation that fails if any operation in `documents` is invalid
  # against `schema`, with GraphQL Inspector: unknown fields or arguments,
  # wrong variable types, duplicate fragment names, and so on.
  #
  #   failOnDeprecated   Also fail on uses of deprecated fields.
  #   maxDepth, maxAliasCount, maxDirectiveCount, maxTokenCount
  #                      Fail on operations that exceed these limits.
  #   apollo             Allow Apollo Client's directives (@client and so on).
  validate =
    {
      schema,
      documents,
      failOnDeprecated ? false,
      maxDepth ? null,
      maxAliasCount ? null,
      maxDirectiveCount ? null,
      maxTokenCount ? null,
      apollo ? false,
    }:
    let
      s = toSchema schema;
      d = toDocuments documents;
      limit = flag: value: lib.optionalString (value != null) "${flag} ${toString value}";
    in
    pkgs.runCommand "codegen-graphql-validate-${sanitize d.name}" { nativeBuildInputs = [ inspector ]; }
      ''
        export HOME="$TMPDIR"
        cd ${d.src}
        ${listFiles "documents" d.name}
        graphql-inspector validate '**/*.{graphql,graphqls,gql}' ${s.sdl} --relativePaths \
          ${lib.optionalString failOnDeprecated "--deprecated"} \
          ${lib.optionalString apollo "--apollo"} \
          ${limit "--maxDepth" maxDepth} \
          ${limit "--maxAliasCount" maxAliasCount} \
          ${limit "--maxDirectiveCount" maxDirectiveCount} \
          ${limit "--maxTokenCount" maxTokenCount}
        touch "$out"
      '';

  # Check derivation that fails if `schema` breaks clients of `against`, with
  # GraphQL Inspector. `against` is a schema, e.g. one from a flake input
  # pinned to your main branch.
  #
  #   rules            GraphQL Inspector's diff rules, e.g.
  #                    [ "suppressRemovalOfDeprecatedField" "ignoreDescriptionChanges" ].
  #   failOnDangerous  Also fail on dangerous changes, like adding an enum
  #                    value or changing an argument's default (the
  #                    `dangerousBreaking` rule).
  breaking =
    {
      schema,
      against,
      rules ? [ ],
      failOnDangerous ? false,
    }:
    let
      s = toSchema schema;
      a = toSchema against;
      allRules = rules ++ lib.optional failOnDangerous "dangerousBreaking";
    in
    pkgs.runCommand "codegen-graphql-breaking-${sanitize s.name}" { nativeBuildInputs = [ inspector ]; }
      ''
        export HOME="$TMPDIR"
        graphql-inspector diff ${a.sdl} ${s.sdl} \
          ${lib.concatMapStringsSep " " (r: "--rule ${lib.escapeShellArg r}") allRules}
        touch "$out"
      '';

  # The changes from `against` to `schema`, grouped into breaking, dangerous,
  # and non-breaking. The output is a single file.
  #
  #   format  markdown | json
  #   rules   GraphQL Inspector's diff rules, as for `breaking`.
  diff =
    {
      schema,
      against,
      format ? "markdown",
      rules ? [ ],
    }:
    let
      s = toSchema schema;
      a = toSchema against;
      ext = if format == "markdown" then "md" else format;
    in
    pkgs.runCommand "codegen-graphql-diff-${sanitize s.name}.${ext}" { } ''
      NODE_PATH=${inspector}/lib/node_modules ${lib.getExe pkgs.nodejs} ${./diff.cjs} \
        ${a.sdl} ${s.sdl} ${lib.escapeShellArg format} ${lib.escapeShellArgs rules} > "$out"
    '';

  # Generate code from a schema and, for clients, its operations. Each
  # generator runs in its own derivation, so changing one only reruns that
  # one.
  #
  #   schema      The schema to generate from.
  #   documents   Operations, for client generators.
  #   generators  List of generator specs, usually from the presets in
  #               `plugins` (see ./plugins.nix). A raw spec is
  #               { out; script; packages ? [ ]; name ? "custom"; }, where
  #               `script` reads "$schema" (the schema as one file) and
  #               "$documents" (a directory of operations), and writes files
  #               under "$dest".
  #   name        Name of the merged output derivation.
  generate =
    {
      schema,
      documents ? null,
      generators,
      name ? null,
    }:
    let
      s = toSchema schema;
      d = if documents == null then null else toDocuments documents;
      baseName = if name != null then name else "codegen-graphql-generated-${sanitize s.name}";
      specs = map (
        g:
        if !(g ? script && g ? out) then
          throw "codegen.graphql.generate: each generator needs `out` and `script` (out = ${g.out or "?"})"
        else if (g.needsDocuments or false) && d == null then
          throw "codegen.graphql.generate: ${g.name} generates code for operations, so it needs `documents`"
        else
          g
      ) (lib.flatten generators);
      # The schema and operations are copied into the working directory and
      # passed as relative paths, so generators that record their inputs
      # (ariadne-codegen) don't write store paths into the code.
      run =
        g:
        pkgs.runCommand
          "codegen-graphql-gen${lib.removePrefix "codegen-graphql-generated" baseName}-${g.name or "custom"}-${sanitize g.out}"
          { nativeBuildInputs = g.packages or [ ]; }
          ''
            export HOME="$TMPDIR"
            dest="$out/"${lib.escapeShellArg g.out}
            mkdir -p "$dest" "$TMPDIR/work"
            cd "$TMPDIR/work"
            cp ${s.sdl} schema.graphql
            schema=schema.graphql
            mkdir documents
            ${lib.optionalString (d != null) "cp -R ${d.src}/. documents/ && chmod -R u+w documents"}
            documents=documents
            ${g.script}
          '';
    in
    common.mergeOutputs {
      tool = "graphql";
      name = baseName;
      parts = map run specs;
      outs = map (g: g.out) specs;
    };

  # A program that copies the output of `generate` into the working tree; see
  # lib/common.nix at the repository root.
  syncApp = common.syncApp "graphql";

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces.
  checkGenerated = common.checkGenerated "graphql";

in
{
  inherit
    packages
    plugins
    schema
    documents
    check
    introspect
    validate
    breaking
    diff
    generate
    syncApp
    checkGenerated
    ;
}
