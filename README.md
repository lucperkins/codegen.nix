# codegen.nix

Schema-driven code generation tools, configured with Nix instead of their own config files.

Each tool is its own flake, in a subdirectory of this repo:

| Tool          | Flake                                           | Replaces                                                     |
| ------------- | ----------------------------------------------- | ------------------------------------------------------------ |
| `buf`         | `github:lucperkins/codegen.nix?dir=buf`         | `buf.yaml`, `buf.gen.yaml`, and `buf.lock`                   |
| `capnp`       | `github:lucperkins/codegen.nix?dir=capnp`       | scripted `capnp compile` invocations for Cap'n Proto         |
| `flatbuffers` | `github:lucperkins/codegen.nix?dir=flatbuffers` | scripted `flatc` invocations for FlatBuffers                 |
| `graphql`     | `github:lucperkins/codegen.nix?dir=graphql`     | `codegen.ts` and other GraphQL generators' config files      |
| `openapi`     | `github:lucperkins/codegen.nix?dir=openapi`     | config files for OpenAPI generators, linters, and diff tools |

Use a tool's flake to depend on just that tool, or `github:lucperkins/codegen.nix` for all of them. Either way, `lib.mkCodegen pkgs` returns one attribute per tool (`(inputs.codegen.lib.mkCodegen pkgs).buf`), and `overlays.default` adds them to `pkgs.codegen`. Each tool's overlay keeps what other tools' overlays added, so you can apply several.

## buf

codegen.nix turns plain Nix values into buf v2 configuration inside the build sandbox, so no buf config files live in your repo. Builds, code generation, linting, breaking-change detection, and format checks are all ordinary derivations. Dependencies come from flake inputs or the Buf Schema Registry (BSR), pinned in Nix instead of `buf.lock`.

### Usage

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "github:lucperkins/codegen.nix?dir=buf";
    googleapis = { url = "github:googleapis/googleapis"; flake = false; };
  };

  outputs = inputs:
    let
      pkgs = inputs.nixpkgs.legacyPackages.aarch64-darwin;
      n = (inputs.codegen.lib.mkCodegen pkgs).buf;

      api = n.module {
        name = "acme";
        src = ./proto;
        deps = [ (n.module { name = "googleapis"; src = inputs.googleapis; }) ];
        lint.use = [ "STANDARD" ];
        breaking.use = [ "FILE" ];
      };

      generated = n.generate {
        module = api;
        managed = {
          enabled = true;
          override = [ { fileOption = "go_package_prefix"; value = "example.com/acme/gen/go"; } ];
        };
        plugins = with n.plugins; [
          (go { out = "gen/go"; })
          (connectGo { out = "gen/go"; })
          (python { out = "gen/python"; })
        ];
      };
    in {
      packages.aarch64-darwin.image = n.image { module = api; };
      apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (n.syncApp { inherit generated; }); };
      checks.aarch64-darwin = {
        lint = n.lint api;
        format = n.formatCheck api;
        generated = n.checkGenerated { inherit generated; src = inputs.self; };
      };
    };
}
```

You can also apply `inputs.codegen.overlays.default` to Nixpkgs and use `pkgs.codegen.buf` in place of `(inputs.codegen.lib.mkCodegen pkgs).buf`.

[`examples/basic`](./examples/basic) is a complete, standalone example flake: a TODO service implemented in Go, Python, and Rust, plus a TypeScript frontend, all generated from one schema. It uses the presets for every language, including [buffa](https://github.com/anthropics/buffa) for Rust.

### From buf to codegen.nix

| buf                                    | codegen.nix                                                                |
| -------------------------------------- | -------------------------------------------------------------------------- |
| `buf.yaml` module entry                | `module { name; src; deps; bsrName; includes; excludes; lint; breaking; }` |
| `buf.yaml` `plugins`, `policies`       | `module { plugins; policies; }`, with policies written as Nix              |
| `buf.yaml` `deps` + `buf.lock`         | `deps = [ (fetchBsr { module; commit; hash; }) ]`, or flake inputs         |
| `buf.gen.yaml`                         | `generate { module or inputs; plugins; managed; }`, with `plugins` presets |
| `buf build`                            | `image { module; format; excludeImports; ... }`                            |
| `buf generate`                         | `nix run .#generate` via `syncApp`                                         |
| `buf generate && git diff --exit-code` | `checkGenerated { generated; src; }`                                       |
| `buf lint`                             | `lint module`                                                              |
| `buf breaking --against ...`           | `breaking { module; against; }` (a module or an image)                     |
| `buf format --diff --exit-code`        | `formatCheck module`                                                       |
| `buf format --write`                   | `formatApp { paths; }`                                                     |

Config attribute names use camelCase (`ignoreOnly`, `enumZeroValueSuffix`, `fileOption`, `includeImports`) and are converted to buf's snake_case. Values such as rule IDs and option names stay as buf spells them. Paths in `excludes`, `ignore`, and `ignoreOnly` are relative to the module's `src`.

`syncApp` and `formatApp` write relative to the git root. If your flake lives in a subdirectory of its repo, pass `subdir = "path/to/flake";`.

### buf.yaml coverage

Everything in a v2 `buf.yaml` has a codegen.nix equivalent, except where noted:

- Module entries: `path` (managed by codegen.nix), `name` (`bsrName`), `includes`, `excludes`, and module-level `lint` and `breaking` with every option.
- `deps` and `buf.lock`: `deps`, with `fetchBsr` for BSR modules.
- Check `plugins`: `{ package; args; options; }`, or `bin` for a binary or `.wasm` file. Their rules go in `lint.use` and `breaking.use` as usual.
- `policies`: each one is a `buf.policy.yaml` written as Nix (`name`, `lint`, `breaking`, `plugins`), plus the `ignore` and `ignoreOnly` that apply it.
- Top-level `lint` and `breaking`: each module is its own workspace, so its own `lint` and `breaking` cover these.
- Not supported: remote BSR check plugins and remote policies. buf fetches them when it runs, so a build can't pin them.

### buf.gen.yaml coverage

Everything in a v2 `buf.gen.yaml` has a codegen.nix equivalent, except where noted:

- `plugins`: `local` (`package` or `bin`, plus `args`), `protoc_builtin` (`protocBuiltin`, with protoc from Nixpkgs), `out`, `opt`, `strategy`, `include_imports`, `include_wkt`, `types`, and `exclude_types`.
- `managed`: `enabled`, `disable`, and `override`, with every rule key. `path` values are relative to the module's `src`, and `module` values match a module's `bsrName`. `fetchBsr` sets that name for you.
- `inputs`: modules (`{ module; paths; excludePaths; types; excludeTypes; }`), single files (`{ module; protoFile; includePackageFiles; }`), and buf images (`{ image; format; compression; ... }`). `module = m;` is shorthand for one module input.
- `clean`: `syncApp` replaces each `out` directory unless you pass `clean = false`.
- `git_repo`, `tarball`, and `zip_archive` inputs: fetch the source with a Nix fetcher and wrap it in a `module`. It gets pinned in `flake.lock` or by hash, and cached.
- Not supported: `remote` plugins. They run on the BSR, so their output can't be pinned or reproduced. `generate` rejects them with an error.

### Plugins

`plugins` has presets for common plugins. Each one fills in the plugin package and its usual options, and takes the same attributes as a raw plugin spec (`out`, `opt`, `includeImports`, `strategy`, and so on). `opt` is added to the preset's defaults.

| Language               | Preset                                           | Plugin                                                         |
| ---------------------- | ------------------------------------------------ | -------------------------------------------------------------- |
| Go                     | `go { paths ? "source_relative"; }`              | protoc-gen-go                                                  |
| Go                     | `connectGo { paths ? "source_relative"; }`       | protoc-gen-connect-go                                          |
| Go                     | `goGrpc { paths ? "source_relative"; }`          | protoc-gen-go-grpc                                             |
| Python                 | `python`, `pyi`                                  | protoc's built-in generators (Google's protobuf runtime)       |
| Python                 | `protobufPy`                                     | protoc-gen-py (protobuf-py runtime)                            |
| Python                 | `connectPython`                                  | protoc-gen-connectrpc (connect-python)                         |
| Rust                   | `buffa { packaging ? true; }`                    | protoc-gen-buffa, plus protoc-gen-buffa-packaging for `mod.rs` |
| Rust                   | `connectRust { buffaModule; packaging ? true; }` | protoc-gen-connect-rust, plus protoc-gen-buffa-packaging       |
| JavaScript, TypeScript | `es { target ? "ts"; }`                          | protoc-gen-es (protobuf-es and connect-es)                     |

Each plugin runs in its own derivation, so changing one plugin or its options reruns only that plugin. The per-plugin results are available as `generated.plugins`, and `generate` fails if two plugins write the same file.

Plugins that Nixpkgs doesn't have are built by codegen.nix and exposed as `packages` (for example `nix build github:lucperkins/codegen.nix#protoc-gen-buffa`). Any other plugin works as a raw spec: `{ package = pkgs.protoc-gen-foo; out = "gen/foo"; }`, or `{ protocBuiltin = "cpp"; out = "gen/cpp"; }` for one built into protoc. Presets and raw specs can be mixed in one list.

### Dependencies from the Buf Schema Registry

`fetchBsr` replaces a `deps` entry and its `buf.lock` pin. It runs `buf export` in a fixed-output derivation, so the commit and hash live in your Nix code:

```nix
protovalidate = n.fetchBsr {
  module = "buf.build/bufbuild/protovalidate";
  commit = "8b6f5f822174457fa6478179e6bb3a88"; # buf registry module commit list ...
  hash = "sha256-huCdLnb3SqZ0qHIYUFVXi9Nyn1pQiiYLgJHHbh2lGBY=";
};

api = n.module { name = "acme"; src = ./proto; deps = [ protovalidate ]; };
```

To add or update a dependency, set `hash = pkgs.lib.fakeHash;`, build, and copy the hash from the error. A BSR module's own dependencies aren't fetched for you: fetch each one and pass it as that module's `deps`. Only public modules work, because the build has no `BUF_TOKEN`.

### Breaking changes against main

To check for breaking changes against your main branch, add the branch as a flake input (`inputs.main = { url = "github:you/repo/main"; flake = false; };`) and pass `against = n.module { name = "acme"; src = "${main}/proto"; };`.

## Cap'n Proto

Cap'n Proto has no config file. Projects usually script `capnp compile` instead, with `-I` import paths, `--src-prefix`, and one `-o` per language, in a Makefile or `build.rs`, with each plugin installed by hand. codegen.nix replaces that script with Nix values: imports are other modules pinned by your flake, and every plugin is a Nix package.

### Usage

With `inputs.codegen.url = "github:lucperkins/codegen.nix?dir=capnp";`:

```nix
let
  c = (inputs.codegen.lib.mkCodegen pkgs).capnp;

  common = c.module { name = "common"; src = ./common; };
  schema = c.module { name = "acme"; src = ./schema; deps = [ common ]; };

  generated = c.generate {
    module = schema;
    plugins = with c.plugins; [
      (go { out = "gen/go"; })
      (rust { out = "src/gen"; })
      (ts { out = "web/src/gen"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (c.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    schema = c.check schema;
    generated = c.checkGenerated { inherit generated; src = inputs.self; };
  };
  packages.aarch64-darwin.defaults = c.eval { module = schema; file = "acme/config.capnp"; name = "defaults"; };
}
```

| capnp                                   | codegen.nix                                            |
| --------------------------------------- | ------------------------------------------------------ |
| `-I<dir>`                               | `deps = [ ... ]`, other modules or plain source trees  |
| `--src-prefix=<dir>`                    | a module's `src`: output paths are relative to it      |
| the files you pass                      | `files`, defaulting to every `.capnp` file under `src` |
| `capnp compile -o<lang>:<dir>`          | `generate { module; plugins; }` with `plugins` presets |
| `capnp compile -o-`                     | `request { module; }`, the CodeGeneratorRequest        |
| `capnp compile` with no output          | `check module`                                         |
| `capnp eval file.capnp name -o<format>` | `eval { module; file; name; format; }`                 |

The standard import paths (`/usr/include`, `/usr/local/include`) are replaced by the module's `src`, its `deps`, and Cap'n Proto's own schemas, so `import "/capnp/c++.capnp"` and `import "/capnp/schema.capnp"` resolve without a dependency. Every file in `src` can import the others with absolute paths such as `"/acme/todo.capnp"`. Only `src`'s files are generated, not those of its dependencies.

`generate` compiles the module into a CodeGeneratorRequest once, then runs each plugin on it in its own derivation, in the plugin's `out` directory. This is what `capnp compile` does, so plugins behave as they do there. Because codegen.nix runs the plugins itself, it can also pass them `args`, which `capnp compile` can't. `syncApp` and `checkGenerated` work as they do for buf.

### Plugins

| Language               | Preset            | Plugin                                            |
| ---------------------- | ----------------- | ------------------------------------------------- |
| C++                    | `cpp`             | capnpc-c++, from the same release as the compiler |
| Rust                   | `rust`            | capnpc-rust (capnproto-rust)                      |
| Java                   | `java`            | capnpc-java (capnproto-java)                      |
| Go                     | `go`              | capnpc-go (go-capnp)                              |
| TypeScript, JavaScript | `ts`, `js`, `dts` | capnpc-ts, capnpc-js, capnpc-dts (capnp-es)       |

A preset adds the import path of its plugin's annotation schema, so a schema can `import "/go.capnp"`, `"/capnp/rust.capnp"`, or `"/capnp/java.capnp"` without a dependency. To use those schemas with `check`, `eval`, or another plugin, add `c.schemas.go`, `c.schemas.rust`, or `c.schemas.java` to `deps`. A raw spec is `{ package; out; args ? [ ]; importPaths ? [ ]; }`, plus `bin` to choose a binary.

The plugins have their own requirements:

- Code from capnpc-c++ only builds against the C++ runtime from the same Cap'n Proto release (`pkgs.capnproto`).
- capnpc-go needs `$Go.package` and `$Go.import` in every file.
- capnpc-java needs `$Java.package` and `$Java.outerClassname` in every file, and doesn't support interfaces.
- capnp-es turns absolute imports into broken relative ones (`/common/x.capnp` becomes `.//common/x.js`), so use relative imports within one source tree for TypeScript. `js` and `dts` also typecheck their output, so they fail on imports they can't resolve.

`capnpc-go` and `capnp-es` aren't in Nixpkgs, so codegen.nix builds them and exposes them as `packages`.

## FlatBuffers

FlatBuffers has no config file either. Projects usually script `flatc` instead, with `-I` include paths, one flag per language, and `-o`, in a Makefile, CMake, or `build.rs`. codegen.nix replaces that script with Nix values, the same way it does for Cap'n Proto.

### Usage

With `inputs.codegen.url = "github:lucperkins/codegen.nix?dir=flatbuffers";`:

```nix
let
  fb = (inputs.codegen.lib.mkCodegen pkgs).flatbuffers;

  common = fb.module { name = "common"; src = ./common; };
  schema = fb.module { name = "acme"; src = ./schema; deps = [ common ]; };

  generated = fb.generate {
    module = schema;
    plugins = with fb.plugins; [
      (cpp { out = "gen/cpp"; args = [ "--gen-object-api" ]; })
      (go { out = "gen/go"; })
      (ts { out = "web/src/gen"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (fb.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    schema = fb.check schema;
    breaking = fb.breaking { module = schema; against = fb.module { name = "acme"; src = "${inputs.main}/schema"; deps = [ common ]; }; };
    generated = fb.checkGenerated { inherit generated; src = inputs.self; };
  };
}
```

| flatc                                           | codegen.nix                                            |
| ----------------------------------------------- | ------------------------------------------------------ |
| `-I <dir>`                                      | `deps = [ ... ]`, other modules or plain source trees  |
| the files you pass                              | `files`, defaulting to every `.fbs` file under `src`   |
| `flatc --<lang> -o <dir>`                       | `generate { module; plugins; }` with `plugins` presets |
| `flatc -b --schema`                             | `schema module`, the binary schemas (`.bfbs`)          |
| `flatc` with no output                          | `check module`                                         |
| `flatc --conform old.fbs new.fbs`               | `breaking { module; against; }`                        |
| `flatc -b schema.fbs data.json`                 | `toBinary { module; file; json; rootType; }`           |
| `flatc -t --strict-json schema.fbs -- data.bin` | `toJson { module; file; binary; rootType; defaults; }` |
| `--require-explicit-ids`                        | `module { requireExplicitIds = true; }`                |

Only `src`'s files are generated, not those of its dependencies. The exception is `ts`, which passes `--gen-all`: flatc's TypeScript entry points re-export the dependencies' files, which would otherwise be missing.

`breaking` runs `flatc --conform` on each schema file that exists in both versions, paired by path. `against` is a module, such as one from a flake input pinned to your main branch, or the output of `schema`. flatc checks wire compatibility. A changed field type, a removed or reordered field, or a changed enum base type fails. Renames, deprecations, removed enum values, and removed tables or files pass.

### Plugins

flatc has every code generator built in, so each preset is flatc's flag for that language: `cpp`, `csharp`, `dart`, `go`, `java`, `kotlin`, `kotlinKmp`, `lobster`, `lua`, `nim`, `php`, `python`, `rust`, `swift`, `ts`, and `jsonschema`. Each takes `out` and `args`, extra flatc flags such as `--gen-object-api`. A raw spec is `{ out; args; }`.

| Layout                             | Languages                                | Example            |
| ---------------------------------- | ---------------------------------------- | ------------------ |
| By namespace                       | Go, Java, Kotlin, C#, Python, TypeScript | `acme/Todo.go`     |
| One file per schema file, in `out` | C++, Rust, Swift, Dart, and the rest     | `todo_generated.h` |

For the second group, schema files in different directories need different names. `jsonschema` needs a `root_type` in every file, so limit the module with `files` to those that have one.

## GraphQL

codegen.nix runs GraphQL Code Generator, genqlient, ariadne-codegen, and graphql-client as derivations, and writes each tool's config from Nix: `codegen.ts`, `genqlient.yaml`, and the ariadne-codegen section of `pyproject.toml`. GraphQL Inspector validates operations and detects breaking changes.

### Usage

With `inputs.codegen.url = "github:lucperkins/codegen.nix?dir=graphql";`:

```nix
let
  g = (inputs.codegen.lib.mkCodegen pkgs).graphql;

  schema = g.schema { name = "todo"; src = ./schema; }; # every .graphql file under ./schema
  operations = g.documents { name = "web"; src = ./web/operations; };

  generated = g.generate {
    inherit schema;
    documents = operations;
    generators = with g.plugins; [
      (graphqlCodegen {
        out = "web/src/gql";
        generates."client/".preset = "client";
        config.enumsAsTypes = true;
      })
      (genqlient { out = "cli/api"; package = "api"; config.optional = "pointer"; })
      (ariadneCodegen { out = "scripts"; package = "todo_client"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (g.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    schema = g.check schema;
    operations = g.validate { inherit schema; documents = operations; maxDepth = 8; };
    breaking = g.breaking { inherit schema; against = g.schema { name = "todo"; src = "${inputs.main}/schema"; }; };
    generated = g.checkGenerated { inherit generated; src = inputs.self; };
  };
}
```

| Function                                                | Tool              | Does                                                           |
| ------------------------------------------------------- | ----------------- | -------------------------------------------------------------- |
| `schema { name; src; }`                                 |                   | A schema file, or a directory of them, combined in path order  |
| `documents { name; src; }`                              |                   | Operations and fragments, for client generators and `validate` |
| `check schema`                                          | GraphQL Inspector | Fails unless the schema is valid                               |
| `introspect { schema; format ? "json"; }`               | GraphQL Inspector | The schema as an introspection result, or as sorted SDL        |
| `validate { schema; documents; maxDepth; apollo; ... }` | GraphQL Inspector | Fails if any operation is invalid against the schema           |
| `breaking { schema; against; rules; failOnDangerous; }` | GraphQL Inspector | Fails if `schema` breaks clients of `against`                  |
| `diff { schema; against; format ? "markdown"; rules; }` | GraphQL Inspector | Writes the changes between two versions, in Markdown or JSON   |
| `generate { schema; documents; generators; }`           | see below         | Generates code from the schema and operations                  |

`breaking` and `diff` take GraphQL Inspector's diff rules by name, such as `suppressRemovalOfDeprecatedField`, `ignoreDescriptionChanges`, and `safeUnreachable`. `failOnDangerous` also fails on dangerous changes, like adding an enum value. `syncApp` and `checkGenerated` work as they do for buf.

### Generators

| Preset                                                            | Tool                                | Replaces                                     |
| ----------------------------------------------------------------- | ----------------------------------- | -------------------------------------------- |
| `graphqlCodegen { generates; config; package; }`                  | GraphQL Code Generator (TypeScript) | `codegen.ts`                                 |
| `genqlient { package; file ? "generated.go"; bindings; config; }` | genqlient (Go clients)              | `genqlient.yaml`                             |
| `ariadneCodegen { package; config; }`                             | ariadne-codegen (Python clients)    | `[tool.ariadne-codegen]` in `pyproject.toml` |
| `rustGraphqlClient { responseDerives; variablesDerives; args; }`  | graphql-client (Rust)               | `#[derive(GraphQLQuery)]` attributes         |

`graphqlCodegen`'s `generates` is its `generates` section, with paths relative to `out`. GraphQL Code Generator is bundled with its maintained plugins and presets: typescript, typescript-operations, typescript-resolvers, typed-document-node, schema-ast, introspection, add, and the client and near-operation-file presets. To use other plugins, pass a package that has them as `package`. Options for genqlient and ariadne-codegen are passed as those tools spell them. Every generator but `graphqlCodegen` generates code for operations, so it needs `documents`.

A raw generator is `{ out; script; packages ? [ ]; }`, where `script` is a shell snippet that reads `"$schema"` (the schema as one file) and `"$documents"` (a directory of operations) and writes files under `"$dest"`.

GraphQL Code Generator, GraphQL Inspector, genqlient, and ariadne-codegen aren't in Nixpkgs, so codegen.nix builds them and exposes them as packages. There's no preset for gqlgen, the Go server generator, because it loads your Go module and its dependencies, which a sandboxed build can't download.

## OpenAPI

codegen.nix runs the usual open source OpenAPI tools as derivations and writes each tool's config file from Nix: the openapi-generator config, `oapi-codegen.yaml`, the openapi-python-client config, and `.spectral.yaml`. Specs can be one file or several, joined with relative `$ref`s.

### Usage

With `inputs.codegen.url = "github:lucperkins/codegen.nix?dir=openapi";`:

```nix
let
  o = (inputs.codegen.lib.mkCodegen pkgs).openapi;

  api = o.spec { name = "todo"; src = ./api; }; # ./api/openapi.yaml plus the files it references

  generated = o.generate {
    spec = api;
    generators = with o.plugins; [
      (oapiCodegen { package = "api"; out = "server/api"; generate = { models = true; stdHttpServer = true; strictServer = true; }; })
      (openapiTypescript { out = "web/src/api"; })
      (openapiGenerator { generator = "kotlin"; out = "android/api"; additionalProperties.packageName = "com.example.api"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (o.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    validate = o.validate api;
    lint = o.lint { spec = api; ruleset = { extends = [ [ "spectral:oas" "recommended" ] ]; rules.operation-tags = "off"; }; };
    breaking = o.breaking { spec = api; against = o.spec { name = "todo"; src = "${inputs.main}/api"; }; };
    generated = o.checkGenerated { inherit generated; src = inputs.self; };
  };
}
```

| Function                                                            | Tool                               | Does                                               |
| ------------------------------------------------------------------- | ---------------------------------- | -------------------------------------------------- |
| `spec { name; src; entry ? "openapi.yaml"; }`                       |                                    | A spec file, or a directory with an entry file     |
| `bundle { spec; composed ? true; format ? "yaml"; }`                | vacuum                             | Joins a multi-file spec into one document          |
| `validate spec`                                                     | openapi-generator (swagger-parser) | Fails unless the spec is valid OpenAPI             |
| `lint { spec; ruleset; failSeverity ? "error"; hardMode ? false; }` | vacuum                             | Lints with a Spectral-style ruleset written in Nix |
| `breaking { spec; against; failOn ? "ERR"; }`                       | oasdiff                            | Fails if `spec` breaks clients of `against`        |
| `changelog { spec; against; format ? "markdown"; }`                 | oasdiff                            | Writes the changes between two versions            |
| `generate { spec; generators; }`                                    | see below                          | Generates code from the composed bundle            |

`generate` bundles the spec first, so every generator gets the same single document. Composed mode turns each referenced file into a named component (`schemas/todo.yaml` becomes `#/components/schemas/todo`), so generated types get proper names. Each generator runs in its own derivation. `syncApp` and `checkGenerated` work as they do for buf.

`lint` defaults to vacuum's recommended rules. A `ruleset` replaces them, so to adjust the recommended rules, extend them as in the example. Rule IDs and severities are passed as written.

### Generators

| Preset                                                                                              | Tool                                                                  | Replaces                                                                          |
| --------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| `openapiGenerator { generator; additionalProperties; globalProperties; typeMappings; ignore; ... }` | openapi-generator, with 50+ generators (`openapi-generator-cli list`) | its config file, `--global-property` and friends, and `.openapi-generator-ignore` |
| `oapiCodegen { package; generate; outputFile; outputOptions; compatibility; importMapping; }`       | oapi-codegen (Go types, clients, and servers)                         | `oapi-codegen.yaml`                                                               |
| `pythonClient { config; meta; }`                                                                    | openapi-python-client                                                 | its config file                                                                   |
| `openapiTypescript { outputFile ? "schema.d.ts"; args; }`                                           | openapi-typescript (for openapi-fetch)                                | command-line flags                                                                |

Attribute names are camelCase and are converted to the case each tool expects: kebab-case for oapi-codegen and snake_case for openapi-python-client. openapi-generator's `additionalProperties` are passed as the generator spells them. A raw generator is `{ out; script; packages ? [ ]; }`, where `script` is a shell snippet that turns `"$spec"` (the bundled spec) into files under `"$dest"`.

openapi-generator also writes boilerplate (`git_push.sh`, `.travis.yml`, `docs/`, `test/`) that most projects don't commit. Pass `ignore = [ "git_push.sh" ".travis.yml" "docs/**" "test/**" ];` to leave it out.

openapi-typescript isn't in Nixpkgs, so codegen.nix builds it and exposes it as a package.

## Development

Each tool's tests are checks in its own flake. The root flake's checks cover the Nix code: nixfmt formatting, deadnix, and statix. Code that every tool shares lives in `lib/`.

```shell
nix flake check ./buf
nix flake check ./capnp
nix flake check ./flatbuffers
nix flake check ./graphql
nix flake check ./openapi
nix flake check ./examples/basic
```

The tool flakes pin the same Nixpkgs as the root flake. After `nix flake update` at the root, update them too (`nix flake update --flake ./buf`, and the same for `./capnp`, `./flatbuffers`, `./graphql`, and `./openapi`).
