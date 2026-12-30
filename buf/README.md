# <img src="https://github.com/bufbuild.png?size=80" width="40" height="40" alt="" align="texttop"> Buf

Part of [codegen.nix](../README.md).
You can find this flake on FlakeHub at [`lucperkins/codegen-buf`](https://flakehub.com/flake/lucperkins/codegen-buf).

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-buf/0.1";
  };

  outputs = inputs: {
    # Your outputs here
  };
}
```

codegen.nix turns Nix values into [Buf](https://buf.build) v2 configuration inside the Nix sandbox, enabling you to provide your Buf configuration in Nix.
Buf builds, code generation, linting, breaking change detection, and format checks are all ordinary derivations.
Dependencies come from flake inputs or from the [Buf Schema Registry](https://buf.build/docs/bsr/) (BSR), Buf's hosted registry of [Protobuf](https://protobuf.dev) modules.
Either way, you pin them in Nix instead of `buf.lock`.

## Usage

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-buf/0.1";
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
        plugins = [
          (n.plugins.go { out = "gen/go"; })
          (n.plugins.connectGo { out = "gen/go"; })
          (n.plugins.python { out = "gen/python"; })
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

[`examples/buf`](../examples/buf) is a complete, standalone example flake: a TODO service implemented in Go, Python, and Rust, plus a TypeScript frontend, all generated from one schema.
It uses the presets for every language, including [buffa](https://github.com/anthropics/buffa) for Rust.

## From Buf to codegen.nix

| Buf                                    | codegen.nix                                                                |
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

Config attribute names use camelCase (`ignoreOnly`, `enumZeroValueSuffix`, `fileOption`, `includeImports`), and codegen.nix converts them to Buf's snake_case.
Values such as rule IDs and option names stay as Buf spells them.
Paths in `excludes`, `ignore`, and `ignoreOnly` are relative to the module's `src`.

`syncApp` and `formatApp` write relative to the Git root.
If your flake lives in a subdirectory of its repo, pass `subdir = "path/to/flake";`.

### What `syncApp` deletes

Give each plugin an `out` directory that holds only generated code.
`syncApp` replaces the whole directory, so code for a schema you removed doesn't linger.
Here's what happens to files in it that aren't part of the new output:

- `syncApp` deletes files that match your last commit and prints their names.
  You can get them back from Git.
- `syncApp` keeps files that Git ignores, such as build caches.
- If there are any others (untracked files, or files with uncommitted changes), `syncApp` lists them and stops before it changes anything.
  Commit or move them, or run `nix run .#generate -- --force` to delete them.

`syncApp` always overwrites files that are part of the new output, even if you edited them.
With `clean = false`, or `out = "."`, it deletes nothing.
`out` and `subdir` must be relative paths that stay inside the project: absolute paths and `..` are errors.

## buf.yaml coverage

Everything in a v2 `buf.yaml` has a codegen.nix equivalent, except where noted:

- Module entries: `path` (managed by codegen.nix), `name` (`bsrName`), `includes`, `excludes`, and module-level `lint` and `breaking` with every option.
- `deps` and `buf.lock`: `deps`, with `fetchBsr` for BSR modules.
- Check `plugins`: `{ package; args; options; }`, or `bin` for a binary or `.wasm` file.
  Their rules go in `lint.use` and `breaking.use` as usual.
- `policies`: each one is a `buf.policy.yaml` written as Nix (`name`, `lint`, `breaking`, `plugins`), plus the `ignore` and `ignoreOnly` that apply it.
- Top-level `lint` and `breaking`: each module is its own workspace, so its own `lint` and `breaking` cover these.
- Not supported: remote BSR check plugins and remote policies.
  See [Limitations](#limitations).

## buf.gen.yaml coverage

Everything in a v2 `buf.gen.yaml` has a codegen.nix equivalent, except where noted:

- `plugins`: `local` (`package` or `bin`, plus `args`), `protoc_builtin` (`protocBuiltin`, with [protoc](https://github.com/protocolbuffers/protobuf) from Nixpkgs), `out`, `opt`, `strategy`, `include_imports`, `include_wkt`, `types`, and `exclude_types`.
- `managed`: `enabled`, `disable`, and `override`, with every rule key.
  `path` values are relative to the module's `src`, and `module` values match a module's `bsrName`.
  `fetchBsr` sets that name for you.
- `inputs`: modules (`{ module; paths; excludePaths; types; excludeTypes; }`), single files (`{ module; protoFile; includePackageFiles; }`), and Buf images (`{ image; format; compression; ... }`).
  `module = m;` is shorthand for one module input.
- `clean`: `syncApp` replaces each `out` directory unless you pass `clean = false`.
  See [What `syncApp` deletes](#what-syncapp-deletes).
- `git_repo`, `tarball`, and `zip_archive` inputs: fetch the source with a Nix fetcher and wrap it in a `module`.
  Nix pins it in `flake.lock` or by hash, and caches it.
- Not supported: `remote` plugins.
  See [Limitations](#limitations).

## Plugins

`plugins` has presets for common plugins.
Each one fills in the plugin package and its usual options, and takes the same attributes as a raw plugin spec (`out`, `opt`, `includeImports`, `strategy`, and so on).
Your `opt` values add to the preset's defaults.

| Language               | Preset                                           | Plugin                                                                                                                            |
| ---------------------- | ------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------- |
| Go                     | `go { paths ? "source_relative"; }`              | [protoc-gen-go](https://pkg.go.dev/google.golang.org/protobuf/cmd/protoc-gen-go)                                                  |
| Go                     | `connectGo { paths ? "source_relative"; }`       | [protoc-gen-connect-go](https://github.com/connectrpc/connect-go)                                                                 |
| Go                     | `goGrpc { paths ? "source_relative"; }`          | [protoc-gen-go-grpc](https://pkg.go.dev/google.golang.org/grpc/cmd/protoc-gen-go-grpc)                                            |
| Python                 | `python`, `pyi`                                  | protoc's built-in generators (Google's Protobuf runtime)                                                                          |
| Python                 | `protobufPy`                                     | protoc-gen-py ([protobuf-py](https://protobufpy.com) runtime)                                                                     |
| Python                 | `connectPython`                                  | protoc-gen-connectrpc ([connect-python](https://github.com/connectrpc/connect-python))                                            |
| Rust                   | `buffa { packaging ? true; }`                    | protoc-gen-buffa, plus protoc-gen-buffa-packaging for `mod.rs`                                                                    |
| Rust                   | `connectRust { buffaModule; packaging ? true; }` | [protoc-gen-connect-rust](https://github.com/connectrpc/connect-rust), plus protoc-gen-buffa-packaging                            |
| JavaScript, TypeScript | `es { target ? "ts"; }`                          | protoc-gen-es ([protobuf-es](https://github.com/bufbuild/protobuf-es) and [connect-es](https://github.com/connectrpc/connect-es)) |

Each plugin runs in its own derivation, so changing one plugin or its options reruns only that plugin.
You can get the per-plugin results from `generated.plugins`, and `generate` fails if two plugins write the same file.

codegen.nix builds the plugins that Nixpkgs doesn't have, and the presets use them automatically.
You can also use them directly from `pkgs.codegen.buf.packages` (for example `pkgs.codegen.buf.packages.protoc-gen-buffa`).
Any other plugin works as a raw spec: `{ package = pkgs.protoc-gen-foo; out = "gen/foo"; }`, or `{ protocBuiltin = "cpp"; out = "gen/cpp"; }` for one built into protoc.
You can mix presets and raw specs in one list.

## Dependencies from the Buf Schema Registry

`fetchBsr` replaces a `deps` entry and its `buf.lock` pin.
It runs `buf export` in a fixed-output derivation, so the commit and hash live in your Nix code:

```nix
protovalidate = n.fetchBsr {
  module = "buf.build/bufbuild/protovalidate";
  commit = "8b6f5f822174457fa6478179e6bb3a88"; # buf registry module commit list ...
  hash = "sha256-huCdLnb3SqZ0qHIYUFVXi9Nyn1pQiiYLgJHHbh2lGBY=";
};

api = n.module { name = "acme"; src = ./proto; deps = [ protovalidate ]; };
```

To add or update a dependency, set `hash = pkgs.lib.fakeHash;`, build, and copy the hash from the error.
`fetchBsr` doesn't fetch a module's own dependencies: fetch each one and pass it as that module's `deps`.
Only public modules work, because the build has no `BUF_TOKEN`.

## Breaking changes against main

To check for breaking changes against your main branch, add the branch as a flake input (`inputs.main = { url = "github:you/repo/main"; flake = false; };`) and pass `against = n.module { name = "acme"; src = "${main}/proto"; };`.

## Limitations

A few Buf features don't fit into codegen.nix, and they're unlikely to in the future either, as they conflict with how Nix builds things.
A Nix build runs in a sandbox with no network access, and it sees only the inputs it declares, each pinned by hash.
The same inputs always give the same output, which is what lets Nix cache builds and reproduce them anywhere.
Downloads are the one exception, through fixed-output derivations such as `fetchBsr`, and only because their hash is known in advance.
Anything that depends on a remote service when it runs, on state that changes, or on secrets breaks that model:

- **Remote plugins** (`remote:` in `buf.gen.yaml`).
  The plugin runs on the BSR, not on your machine, so a build would send your schema to a service and depend on whatever that service returns, which you can't pin or reproduce offline.
  Use a local plugin `package` instead.
  `generate` rejects remote plugins with an error.
- **Remote check plugins and remote policies** in `buf.yaml`.
  Buf downloads them while it runs, so a lint or breaking check would depend on something that's neither declared nor pinned.
  Package the plugin with Nix and pass it as `{ package; }` or `{ bin; }`, and write the policy in Nix.
- **Private BSR modules.** Fetching one needs a `BUF_TOKEN`, and Nix copies any secret you give a derivation into the Nix store, where every user on the machine can read it.
  `fetchBsr` only works with public modules.
  For a private module, pull its source in with a flake input that your own Git credentials can fetch, and wrap it in `module`.
- **Labels and `buf dep update`.** A label such as `main` points to different commits over time, so its hash stops matching as soon as it moves.
  Pin a commit ID in `fetchBsr`, and update it on purpose by changing `commit` and `hash`.
- **Checking breaking changes against a Git ref** (`--against '.git#branch=main'`).
  The sandbox has no `.git` directory and no network.
  Add the branch as a flake input instead, as described in [Breaking changes against main](#breaking-changes-against-main).
  `flake.lock` pins it then, so the check is reproducible.
- **Commands that change things outside the build**, such as `buf push` and `buf registry ...`.
  They change state on a remote service, and that's not what a build is for.
  You can run them from a dev shell or wrap them in an app, but they can't be checks or packages.

Interactive tools such as `buf curl`, `buf convert`, and `buf lsp` don't produce build outputs, so codegen.nix doesn't wrap them.
Run them from a dev shell with `pkgs.buf`.

## Development

This flake's tests are its checks, and the example has its own.
From the repository root:

```shell
nix flake check ./buf
nix flake check ./examples/buf
```
