# Generator presets for `generate`. OpenAPI generators don't share a plugin
# protocol the way protoc and capnp plugins do, so a generator spec is a shell
# snippet that turns `$spec` (the bundled spec, as YAML) into files under
# `$dest` (the generator's `out` directory):
#
#   { out = "gen/foo"; script = ''foo-gen "$spec" -o "$dest"''; packages = [ pkgs.foo-gen ]; }
#
# Each preset writes its generator's config file from Nix values, in place of
# the openapi-generator config, oapi-codegen.yaml, and so on that would
# otherwise live in your repo. Attribute names are camelCase and are converted
# to whatever each generator expects; values are passed as written.
{
  pkgs,
  lib,
  packages,
}:

let
  json = builtins.toJSON;

  camelTo =
    sep: s:
    lib.concatMapStrings (c: if lib.toLower c != c then sep + lib.toLower c else c) (
      lib.stringToCharacters s
    );
  renameKeys = f: lib.mapAttrs' (n: v: lib.nameValuePair (f n) v);

  # openapi-generator's comma-separated key=value lists.
  keyValues = attrs: lib.concatStringsSep "," (lib.mapAttrsToList (k: v: "${k}=${toString v}") attrs);
  optionalFlag =
    flag: attrs: lib.optionalString (attrs != { }) "${flag}=${lib.escapeShellArg (keyValues attrs)}";

  writeConfig = name: value: pkgs.writeText name (json value);
in
{
  # Any of openapi-generator's 50+ generators, e.g. "go", "typescript-fetch",
  # "python", "kotlin", "rust", "spring". See `openapi-generator-cli list`.
  #
  #   generator             Generator name (`-g`).
  #   additionalProperties  The generator's options (`-c`); names as the
  #                         generator spells them, e.g. { packageName = "todo"; }.
  #   globalProperties      `--global-property`, e.g. { models = ""; apis = ""; }
  #                         to generate only models and APIs.
  #   typeMappings, importMappings, schemaMappings
  #                         `--type-mappings` and friends.
  #   ignore                Lines of .openapi-generator-ignore, e.g.
  #                         [ "git_push.sh" ".travis.yml" "test/**" "docs/**" ].
  #   args                  Extra command-line arguments.
  openapiGenerator =
    {
      generator,
      out,
      additionalProperties ? { },
      globalProperties ? { },
      typeMappings ? { },
      importMappings ? { },
      schemaMappings ? { },
      ignore ? [ ],
      args ? [ ],
    }:
    {
      inherit out;
      name = "openapi-generator-${generator}";
      packages = [ pkgs.openapi-generator-cli ];
      script = ''
        ${lib.optionalString (ignore != [ ]) ''
          cp ${pkgs.writeText "openapi-generator-ignore" (lib.concatLines ignore)} "$dest/.openapi-generator-ignore"
        ''}
        openapi-generator-cli generate -i "$spec" -g ${lib.escapeShellArg generator} -o "$dest" \
          ${
            lib.optionalString (
              additionalProperties != { }
            ) "-c ${writeConfig "config.json" additionalProperties}"
          } \
          ${optionalFlag "--global-property" globalProperties} \
          ${optionalFlag "--type-mappings" typeMappings} \
          ${optionalFlag "--import-mappings" importMappings} \
          ${optionalFlag "--schema-mappings" schemaMappings} \
          ${lib.escapeShellArgs args} > "$TMPDIR/openapi-generator.log" \
          || { cat "$TMPDIR/openapi-generator.log" >&2; exit 1; }
      '';
    };

  # Go types, clients, and servers, with oapi-codegen. Replaces its config
  # file; keys are converted to kebab-case.
  #
  #   package        Go package name.
  #   generate       What to generate, e.g. { models = true; client = true; }
  #                  or { stdHttpServer = true; strictServer = true; }.
  #   outputFile     File name under `out`. Defaults to "<package>.gen.go".
  #   outputOptions, compatibility
  #                  oapi-codegen's `output-options` and `compatibility`.
  #   importMapping  `import-mapping`, passed as written.
  oapiCodegen =
    {
      package,
      out,
      generate ? {
        models = true;
      },
      outputFile ? "${package}.gen.go",
      outputOptions ? { },
      compatibility ? { },
      importMapping ? { },
    }:
    let
      config = {
        inherit package;
        generate = renameKeys (camelTo "-") generate;
        output = outputFile;
      }
      // lib.optionalAttrs (outputOptions != { }) {
        output-options = renameKeys (camelTo "-") outputOptions;
      }
      // lib.optionalAttrs (compatibility != { }) {
        compatibility = renameKeys (camelTo "-") compatibility;
      }
      // lib.optionalAttrs (importMapping != { }) { import-mapping = importMapping; };
    in
    {
      inherit out;
      name = "oapi-codegen";
      # oapi-codegen formats its output with the go command.
      packages = [
        pkgs.oapi-codegen
        pkgs.go
      ];
      script = ''
        export GOCACHE="$TMPDIR/go-cache" GOPATH="$TMPDIR/go" GOTOOLCHAIN=local GOFLAGS=-mod=mod
        cd "$dest"
        oapi-codegen -config ${writeConfig "oapi-codegen.json" config} "$spec"
      '';
    };

  # Python clients, with openapi-python-client. Replaces its config file;
  # top-level keys are converted to snake_case, e.g.
  # { projectNameOverride = "todo-client"; postHooks = [ ]; }.
  #
  #   meta  Packaging metadata to write: "uv", "pdm", "poetry", "setup", or
  #         "none" for just the package. Defaults to the generator's default.
  pythonClient =
    {
      out,
      config ? { },
      meta ? null,
    }:
    {
      inherit out;
      name = "openapi-python-client";
      packages = [ pkgs.openapi-python-client ];
      script = ''
        export RUFF_CACHE_DIR="$TMPDIR/ruff-cache"
        openapi-python-client generate --path "$spec" --output-path "$dest" --overwrite \
          ${lib.optionalString (meta != null) "--meta ${lib.escapeShellArg meta}"} \
          ${lib.optionalString (
            config != { }
          ) "--config ${writeConfig "openapi-python-client.json" (renameKeys (camelTo "_") config)}"}
      '';
    };

  # TypeScript types for paths and schemas, with openapi-typescript, as used
  # by openapi-fetch.
  #
  #   outputFile  File name under `out`. Defaults to "schema.d.ts".
  #   args        Extra arguments, e.g. [ "--enum" "--immutable" ].
  openapiTypescript =
    {
      out,
      outputFile ? "schema.d.ts",
      args ? [ ],
    }:
    {
      inherit out;
      name = "openapi-typescript";
      packages = [ packages.openapi-typescript ];
      script = ''
        openapi-typescript "$spec" -o "$dest/"${lib.escapeShellArg outputFile} ${lib.escapeShellArgs args} > /dev/null
      '';
    };
}
