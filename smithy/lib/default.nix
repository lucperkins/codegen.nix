# codegen.nix for Smithy: code generation, linting, and breaking-change
# detection for Smithy models, configured with Nix.
#
# `smithy build` reads smithy-build.json, which lists a project's models, the
# Maven packages it depends on, and the plugins to run. Here a model is plain
# Nix, the models it depends on can come from your flake's inputs, and every
# jar is fetched by Nix (see ./maven.nix). The smithy-build.json that the CLI
# needs is written inside the build sandbox.
{
  pkgs,
  lib ? pkgs.lib,
  smithy-cli ? pkgs.smithy-cli,
  jre ? pkgs.jre_headless,
}:

let
  common = import ./common.nix { inherit pkgs lib; };
  inherit (common) sanitize depClosure;
  inherit (import ./maven.nix { inherit pkgs lib; }) maven isLibrary jarsOf;
  plugins = import ./plugins.nix { inherit pkgs lib libraries; };

  isModel = x: builtins.isAttrs x && (x._type or null) == "codegen-smithy-model";

  isModelFile = f: f.hasExt "smithy" || f.hasExt "json";

  # Only copy model files from local paths so that unrelated edits elsewhere
  # in the repo don't trigger rebuilds. Store paths are used as is.
  modelSource =
    src:
    if builtins.isPath src then
      lib.fileset.toSource {
        root = if builtins.readFileType src == "regular" then dirOf src else src;
        fileset =
          if builtins.readFileType src == "regular" then src else lib.fileset.fileFilter isModelFile src;
      }
    else
      src;

  # Accept a model, or anything usable as a source tree, as a dependency.
  toModel =
    x:
    if isModel x then
      x
    else
      model {
        name = if builtins.isPath x then baseNameOf x else (x.name or (baseNameOf (toString x)));
        src = x;
      };

  # A model's libraries, including those of the models it depends on.
  librariesOf = m: lib.concatMap (x: x.libraries) ([ m ] ++ depClosure m);

  # Command-line arguments for a model's files and those it depends on.
  modelArgs = m: lib.escapeShellArgs (map (x: "${x.src}") ([ m ] ++ depClosure m));

  # Shell snippet that defines `smithy`: the CLI with `libs` on its class path.
  # Its own wrapper can't add to the class path. `--discover` loads the models
  # in the jars, such as trait definitions.
  setup = libs: ''
    export HOME="$TMPDIR"
    export CLASSPATH=${lib.escapeShellArg "${smithy-cli}/share/smithy-cli/lib/*:${lib.concatStringsSep ":" (jarsOf libs)}"}
    smithy() {
      ${lib.getExe jre} -Duser.home="$TMPDIR" software.amazon.smithy.cli.SmithyCli "$@"
    }
    cd "$TMPDIR"
  '';

  # Shell snippet that runs a `smithy` command that reports validation events,
  # and fails if there are any at `failSeverity` or above. The CLI itself only
  # fails for DANGER and ERROR.
  failOn =
    context: failSeverity: command: args:
    let
      severities = [
        "NOTE"
        "WARNING"
        "DANGER"
        "ERROR"
      ];
    in
    if !lib.elem failSeverity severities then
      throw "${context}: `failSeverity` must be one of ${lib.concatStringsSep ", " severities}: ${failSeverity}"
    else if failSeverity == "ERROR" then
      # DANGER events are reported, but only ERROR ones count.
      ''
        smithy ${command} --no-config --no-color --severity NOTE ${args} || true
        smithy ${command} --no-config --no-color --quiet --format csv --severity ERROR ${args} > events.csv || true
        ${countEvents}
      ''
    else
      ''
        smithy ${command} --no-config --no-color --severity ${
          if failSeverity == "NOTE" then "NOTE" else "WARNING"
        } ${args}
        ${lib.optionalString (failSeverity != "DANGER") ''
          smithy ${command} --no-config --no-color --quiet --format csv --severity ${failSeverity} ${args} > events.csv
          ${countEvents}
        ''}
      '';

  # The first line of the CSV is a header. If it's missing, the CLI failed.
  countEvents = ''
    if ! grep -q '^severity,' events.csv || [ "$(wc -l < events.csv)" -gt 1 ]; then
      echo "codegen.smithy: found events at or above the severity that fails this check" >&2
      exit 1
    fi
  '';

  # --- public API ----------------------------------------------------------

  # A Smithy model: a directory of .smithy (or JSON AST) files plus what they
  # depend on.
  #
  #   name   Identifier for the model (used in derivation names).
  #   src    Directory of model files, or a single file.
  #   deps   Libraries (`libraries.traits`, or your own from `maven`) and other
  #          models (or plain source trees) whose shapes this one uses.
  model =
    {
      name,
      src,
      deps ? [ ],
    }:
    {
      _type = "codegen-smithy-model";
      inherit name;
      src = modelSource src;
      libraries = lib.filter isLibrary deps;
      deps = map toModel (lib.filter (d: !isLibrary d) deps);
    };

  # Jars that codegen.nix pins, for `deps`. Those of the generators that have
  # presets are here too, but the presets add them by themselves.
  #
  #   traits   aws.protocols, smithy.protocols, aws.api, aws.auth,
  #            smithy.framework, and smithy.waiters.
  #   linters  Smithy's linters; `lint` adds these itself.
  #
  # To update one, change its versions here, then write its file in ./locks with
  # `lockApp { inherit (libraries.<name>) dependencies; file = ...; }`.
  libraries =
    lib.mapAttrs
      (name: dependencies: maven { lockFile = ./locks + "/${name}.json"; } // { inherit dependencies; })
      {
        traits = [
          "software.amazon.smithy:smithy-aws-traits:1.75.0"
          "software.amazon.smithy:smithy-protocol-traits:1.75.0"
          "software.amazon.smithy:smithy-validation-model:1.75.0"
          "software.amazon.smithy:smithy-waiters:1.75.0"
        ];
        linters = [ "software.amazon.smithy:smithy-linters:1.75.0" ];
        openapi = [ "software.amazon.smithy:smithy-openapi:1.75.0" ];
        typescript = [
          "software.amazon.smithy.typescript:smithy-typescript-codegen:0.56.0"
          "software.amazon.smithy.typescript:smithy-aws-typescript-codegen:0.56.0"
        ];
        rust = [
          "software.amazon.smithy.rust:codegen-client:0.1.46"
          "software.amazon.smithy.rust:codegen-server:0.1.46"
          # The generators depend on this without giving a version.
          "org.jetbrains.kotlin:kotlin-stdlib-jdk8:2.1.0"
        ];
        java = [
          "software.amazon.smithy.java:codegen-plugin:1.9.1"
          # Each mode and protocol needs its runtime on the class path.
          "software.amazon.smithy.java:client-core:1.9.1"
          "software.amazon.smithy.java:server-api:1.9.1"
          "software.amazon.smithy.java:aws-client-restjson:1.9.1"
          "software.amazon.smithy.java:aws-server-restjson:1.9.1"
          "software.amazon.smithy.java:client-rpcv2-cbor:1.9.1"
          "software.amazon.smithy.java:server-rpcv2-cbor:1.9.1"
        ];
      };

  # Check derivation that fails unless the model is valid.
  validate =
    model:
    let
      m = toModel model;
    in
    pkgs.runCommand "codegen-smithy-validate-${sanitize m.name}" { } ''
      ${setup (librariesOf m)}
      smithy validate --discover --no-config --no-color ${modelArgs m}
      touch "$out"
    '';

  # Check derivation that validates the model with extra validators, such as
  # those in smithy-linters. All of these are model metadata, which would
  # otherwise be in a .smithy file:
  #
  #   validators         e.g. [ { name = "CamelCase"; } { name = "UnreferencedShape"; } ]
  #   suppressions       e.g. [ { id = "UnreferencedShape"; namespace = "acme.todo"; reason = "..."; } ]
  #   severityOverrides  e.g. [ { id = "CamelCase"; namespace = "*"; severity = "DANGER"; } ]
  #   failSeverity       Lowest severity that fails the check: NOTE, WARNING,
  #                      DANGER, or ERROR.
  #   deps               More libraries, for validators of your own.
  lint =
    {
      model,
      validators ? [ ],
      suppressions ? [ ],
      severityOverrides ? [ ],
      failSeverity ? "WARNING",
      deps ? [ ],
    }:
    let
      m = toModel model;
      metadata = pkgs.writeText "lint.json" (
        builtins.toJSON {
          smithy = "2.0";
          metadata = lib.filterAttrs (_: v: v != [ ]) {
            inherit validators suppressions severityOverrides;
          };
        }
      );
    in
    pkgs.runCommand "codegen-smithy-lint-${sanitize m.name}" { } ''
      ${setup (librariesOf m ++ [ libraries.linters ] ++ deps)}
      ${failOn "codegen.smithy.lint" failSeverity "validate --discover" "${modelArgs m} ${metadata}"}
      touch "$out"
    '';

  # Check derivation that fails if `smithy format` would change any of the
  # model's files.
  format =
    model:
    let
      m = toModel model;
    in
    pkgs.runCommand "codegen-smithy-format-${sanitize m.name}" { } ''
      ${setup [ ]}
      smithy format --check --no-config --no-color ${m.src}
      touch "$out"
    '';

  # Check derivation that fails if `model` breaks users of `against`, with
  # `smithy diff`. `against` is a model, e.g. one from a flake input pinned to
  # your main branch.
  #
  #   failSeverity  Lowest severity that fails the check: NOTE, WARNING,
  #                 DANGER, or ERROR.
  breaking =
    {
      model,
      against,
      failSeverity ? "DANGER",
    }:
    let
      m = toModel model;
      a = toModel against;
      # `smithy diff` takes one path for each side, and doesn't load the models
      # in jars on the class path, so this puts those in the directory too.
      gather = dir: x: ''
        mkdir ${dir}
        n=0
        for src in ${modelArgs x}; do
          cp -R "$src" "${dir}/$n"
          n=$((n + 1))
        done
        for jar in ${lib.escapeShellArgs (jarsOf (librariesOf x))}; do
          cp "$jar" ${dir}/
        done
      '';
    in
    pkgs.runCommand "codegen-smithy-breaking-${sanitize m.name}" { } ''
      ${setup (librariesOf m ++ librariesOf a)}
      ${gather "old" a}
      ${gather "new" m}
      ${failOn "codegen.smithy.breaking" failSeverity "diff" "--mode arbitrary --old old --new new"}
      touch "$out"
    '';

  # The model and everything it depends on as one JSON AST document, which
  # tools that don't parse the Smithy IDL can read. The output is a single
  # file.
  ast =
    model:
    let
      m = toModel model;
    in
    pkgs.runCommand "codegen-smithy-ast-${sanitize m.name}.json" { } ''
      ${setup (librariesOf m)}
      # `smithy ast` can't load the models in jars, but `smithy build` can.
      smithy build --discover --no-config --quiet --no-color --output "$TMPDIR/build" ${modelArgs m}
      cp "$TMPDIR/build/source/model/model.json" "$out"
    '';

  # Generate code from a model, like `smithy build`. Each plugin runs in its
  # own derivation with its own class path, so changing one only reruns that
  # one, and generators built for different Smithy versions don't conflict.
  #
  #   model       The model to generate from.
  #   plugins     List of plugin specs, usually from the presets in `plugins`
  #               (see ./plugins.nix). A raw spec has:
  #                 out       where its files go
  #                 plugin    the plugin's name, as in smithy-build.json
  #                 settings  the plugin's settings
  #                 deps      libraries that provide the plugin, from `maven`
  #                 path      a subdirectory of its output to use, in place of
  #                           all of it
  #                 packages  programs that it runs
  #   transforms  Changes to the model before the plugins run, as in a
  #               smithy-build.json projection, e.g.
  #                 [ { name = "excludeShapesByTag"; args.tags = [ "internal" ]; } ]
  #   name        Name of the merged output derivation.
  generate =
    {
      model,
      plugins,
      transforms ? [ ],
      name ? null,
    }:
    let
      m = toModel model;
      baseName = if name != null then name else "codegen-smithy-generated-${sanitize m.name}";
      specs = map (
        p:
        if p ? plugin && p ? out then
          p
        else
          throw "codegen.smithy.generate: each plugin needs `out` and `plugin` (out = ${p.out or "?"})"
      ) (lib.flatten plugins);
      run =
        p:
        let
          config = pkgs.writeText "smithy-build.json" (
            builtins.toJSON {
              version = "1.0";
              projections.codegen = {
                inherit transforms;
                plugins.${p.plugin} = p.settings or { };
              };
            }
          );
          path = common.relativePath "codegen.smithy.generate" "path" (p.path or ".");
        in
        pkgs.runCommand
          "codegen-smithy-gen${lib.removePrefix "codegen-smithy-generated" baseName}-${sanitize p.plugin}-${sanitize p.out}"
          { nativeBuildInputs = p.packages or [ ]; }
          ''
            ${setup (librariesOf m ++ (p.deps or [ ]))}
            smithy build --discover --no-color --config ${config} --projection codegen \
              --output "$TMPDIR/build" ${modelArgs m} > build.log 2>&1 \
              || { cat build.log >&2; exit 1; }
            generated="$TMPDIR/build/codegen/"${lib.escapeShellArg p.plugin}/${lib.escapeShellArg path}
            if [ ! -d "$generated" ]; then
              cat build.log >&2
              echo "codegen.smithy.generate: ${p.plugin} didn't write any files to "${lib.escapeShellArg path} >&2
              exit 1
            fi
            dest="$out/"${lib.escapeShellArg p.out}
            mkdir -p "$dest"
            cp -R "$generated/." "$dest/"
          '';
    in
    common.mergeOutputs {
      tool = "smithy";
      name = baseName;
      parts = map run specs;
      outs = map (p: p.out) specs;
    };

  # A program that resolves Maven packages with `smithy lock` and writes the
  # result to `file` for `maven`. It needs the network, so it's an app instead
  # of a derivation.
  #
  #   dependencies  Maven coordinates, e.g. [ "com.example:traits:1.0.0" ].
  #   file          Where to write the lock file, relative to the current
  #                 directory.
  #   repositories  Maven repository URLs. Defaults to Maven Central.
  lockApp =
    {
      dependencies,
      file ? "smithy-lock.json",
      repositories ? [ ],
    }:
    pkgs.writeShellApplication {
      name = "codegen-smithy-lock";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.jq
        smithy-cli
      ];
      text = ''
        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT
        export SMITHY_MAVEN_CACHE="$tmp/cache"
        cp ${
          pkgs.writeText "smithy-build.json" (
            builtins.toJSON {
              version = "1.0";
              maven = {
                inherit dependencies;
              }
              // lib.optionalAttrs (repositories != [ ]) {
                repositories = map (url: { inherit url; }) repositories;
              };
            }
          )
        } "$tmp/smithy-build.json"
        (cd "$tmp" && smithy lock)
        jq . "$tmp/smithy-lock.json" > "$tmp/formatted.json"
        cp "$tmp/formatted.json" ${lib.escapeShellArg file}
        echo "codegen: wrote "${lib.escapeShellArg file}
      '';
    };

  # A program that copies the output of `generate` into the working tree; see
  # common.nix.
  syncApp = common.syncApp "smithy";

  # Check derivation that fails if the generated code committed under `src`
  # differs from what `generate` produces.
  checkGenerated = common.checkGenerated "smithy";

in
{
  inherit
    libraries
    plugins
    model
    maven
    lockApp
    validate
    lint
    format
    breaking
    ast
    generate
    syncApp
    checkGenerated
    ;
}
