# Generator presets for `generate`. GraphQL generators don't share a plugin
# protocol, so a generator spec is a shell snippet that reads `$schema` (the
# schema as one SDL file) and `$documents` (a directory of operations) and
# writes files under `$dest` (the generator's `out` directory):
#
#   { out = "gen/foo"; script = ''foo-gen "$schema" -o "$dest"''; packages = [ pkgs.foo-gen ]; }
#
# Each preset writes its generator's config file from Nix values, in place of
# the codegen.ts, genqlient.yaml, and so on that would otherwise live in your
# repo. Option names are passed as each generator spells them.
{
  pkgs,
  lib,
  packages,
}:

let
  writeJSON = name: value: pkgs.writeText name (builtins.toJSON value);

  # The glob for every operation file under $documents.
  documentsGlob = "documents/**/*.{graphql,gql}";
in
{
  # GraphQL Code Generator, replacing codegen.ts. Generates TypeScript (and
  # anything else its bundled plugins do) for a schema and, optionally, its
  # operations.
  #
  #   generates  Its `generates` section: output paths, relative to `out`, to
  #              their plugins and options, e.g.
  #                {
  #                  "client/" = { preset = "client"; };
  #                  "resolvers.ts" = {
  #                    plugins = [ "typescript" "typescript-resolvers" ];
  #                    config.useIndexSignature = true;
  #                  };
  #                }
  #   config     Options for every output (its top-level `config`).
  #
  # The bundled plugins and presets are typescript, typescript-operations,
  # typescript-resolvers, typed-document-node, schema-ast, introspection,
  # add, and the client and near-operation-file presets. To use others, pass
  # a `graphql-codegen` package that has them as `package`.
  graphqlCodegen =
    {
      out,
      generates,
      config ? { },
      package ? packages.graphql-codegen,
    }:
    let
      codegenConfig = {
        schema = "schema.graphql";
        documents = documentsGlob;
        ignoreNoDocuments = true;
        generates = lib.mapAttrs' (path: lib.nameValuePair "gen/${path}") generates;
      }
      // lib.optionalAttrs (config != { }) { inherit config; };
    in
    {
      inherit out;
      name = "graphql-codegen";
      packages = [ package ];
      script = ''
        cp ${writeJSON "codegen.json" codegenConfig} codegen.json
        CI=1 graphql-codegen --config codegen.json > "$TMPDIR/graphql-codegen.log" 2>&1 \
          || { cat "$TMPDIR/graphql-codegen.log" >&2; exit 1; }
        cp -R gen/. "$dest/"
      '';
    };

  # Typed Go clients for the operations, with genqlient, replacing
  # genqlient.yaml.
  #
  #   package     Go package name.
  #   file        File name under `out`. Defaults to "generated.go".
  #   bindings    Map GraphQL types to Go types, e.g.
  #                 { DateTime = { type = "time.Time"; }; }
  #   config      Other genqlient options, as genqlient.yaml spells them, e.g.
  #                 { optional = "pointer"; use_struct_references = true; }
  genqlient =
    {
      out,
      package,
      file ? "generated.go",
      bindings ? { },
      config ? { },
    }:
    let
      genqlientConfig = {
        schema = "schema.graphql";
        generated = "gen/${file}";
        inherit package;
      }
      // lib.optionalAttrs (bindings != { }) { inherit bindings; }
      // config;
    in
    {
      inherit out;
      name = "genqlient";
      needsDocuments = true;
      # genqlient formats and fixes imports with the go command.
      packages = [
        packages.genqlient
        pkgs.go
        pkgs.jq
      ];
      script = ''
        export GOCACHE="$TMPDIR/go-cache" GOPATH="$TMPDIR/go" GOTOOLCHAIN=local GOPROXY=off
        # genqlient fails on a glob that matches nothing, so list the files.
        find documents \( -name '*.graphql' -o -name '*.gql' \) -type f | LC_ALL=C sort |
          jq -R . | jq -s '{ operations: . }' |
          jq -s '.[0] * .[1]' ${writeJSON "genqlient.yaml" genqlientConfig} - > genqlient.yaml
        # It warns that it isn't in a Go module, which doesn't matter here.
        genqlient genqlient.yaml 2> "$TMPDIR/genqlient.log" \
          || { cat "$TMPDIR/genqlient.log" >&2; exit 1; }
        cp -R gen/. "$dest/"
      '';
    };

  # Typed Python clients for the operations (pydantic models and an httpx
  # client), with ariadne-codegen, replacing the [tool.ariadne-codegen]
  # section of pyproject.toml.
  #
  #   package  Python package name, written to `out`/<package>.
  #   config   Other ariadne-codegen options, as it spells them, e.g.
  #              { client_name = "TodoClient"; async_client = false; }
  ariadneCodegen =
    {
      out,
      package ? "graphql_client",
      config ? { },
    }:
    let
      toml = (pkgs.formats.toml { }).generate "ariadne-codegen.toml" {
        tool.ariadne-codegen = {
          schema_path = "schema.graphql";
          queries_path = "documents";
          target_package_name = package;
          target_package_path = "gen";
        }
        // config;
      };
    in
    {
      inherit out;
      name = "ariadne-codegen";
      needsDocuments = true;
      packages = [ packages.ariadne-codegen ];
      script = ''
        export RUFF_CACHE_DIR="$TMPDIR/ruff-cache"
        mkdir gen
        ariadne-codegen --config ${toml} client > "$TMPDIR/ariadne-codegen.log" \
          || { cat "$TMPDIR/ariadne-codegen.log" >&2; exit 1; }
        cp -R gen/. "$dest/"
      '';
    };

  # Rust types for the operations, with graphql-client's CLI (as its
  # `#[derive(GraphQLQuery)]` would generate). Writes one module per
  # operation file, at the file's path with an .rs extension.
  #
  #   responseDerives   Extra derives for response types, e.g. [ "Debug" "PartialEq" ].
  #   variablesDerives  Extra derives for variables types.
  #   args              Extra arguments, e.g. [ "--custom-scalars-module" "crate::scalars" ].
  rustGraphqlClient =
    {
      out,
      responseDerives ? [ ],
      variablesDerives ? [ ],
      args ? [ ],
    }:
    let
      derives =
        flag: list:
        lib.optionalString (list != [ ]) "${flag} ${lib.escapeShellArg (lib.concatStringsSep "," list)}";
    in
    {
      inherit out;
      name = "graphql-client";
      needsDocuments = true;
      packages = [
        pkgs.graphql-client
        pkgs.rustfmt
      ];
      script = ''
        schema="$PWD/$schema"
        cd documents
        find . \( -name '*.graphql' -o -name '*.gql' \) -type f -printf '%P\n' | LC_ALL=C sort |
          while IFS= read -r f; do
            mkdir -p "$dest/$(dirname "$f")"
            graphql-client generate --schema-path "$schema" --output-directory "$dest/$(dirname "$f")" \
              ${derives "--response-derives" responseDerives} \
              ${derives "--variables-derives" variablesDerives} \
              ${lib.escapeShellArgs args} "$f"
          done
      '';
    };
}
