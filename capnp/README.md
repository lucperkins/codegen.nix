# <img src="https://github.com/capnproto.png?size=80" width="40" height="40" alt="" align="texttop"> Cap'n Proto

Part of [codegen.nix](../README.md).
You can find this flake on FlakeHub at [`lucperkins/codegen-capnp`](https://flakehub.com/flake/lucperkins/codegen-capnp).

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-capnp/0.1";
  };

  outputs = inputs: {
    # Your outputs here
  };
}
```

[Cap'n Proto](https://capnproto.org) has no config file.
Projects usually script `capnp compile` instead, with `-I` import paths, `--src-prefix`, and one `-o` per language, in a Makefile or `build.rs`, with each plugin installed by hand.
codegen.nix replaces that script with Nix values: imports are other modules pinned by your flake, and every plugin is a Nix package.

## Usage

With the `codegen` input from the example above:

```nix
let
  c = (inputs.codegen.lib.mkCodegen pkgs).capnp;

  common = c.module { name = "common"; src = ./common; };
  schema = c.module { name = "acme"; src = ./schema; deps = [ common ]; };

  generated = c.generate {
    module = schema;
    plugins = [
      (c.plugins.go { out = "gen/go"; })
      (c.plugins.rust { out = "src/gen"; })
      (c.plugins.ts { out = "web/src/gen"; })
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

[`examples/capnp`](../examples/capnp) is a complete, standalone example flake: a Go program writes a TODO list that a Rust program reads, from one schema with a dependency module.
It also uses `eval` to turn a schema constant into a binary message.

| capnp                                   | codegen.nix                                            |
| --------------------------------------- | ------------------------------------------------------ |
| `-I<dir>`                               | `deps = [ ... ]`, other modules or plain source trees  |
| `--src-prefix=<dir>`                    | a module's `src`: output paths are relative to it      |
| the files you pass                      | `files`, defaulting to every `.capnp` file under `src` |
| `capnp compile -o<lang>:<dir>`          | `generate { module; plugins; }` with `plugins` presets |
| `capnp compile -o-`                     | `request { module; }`, the CodeGeneratorRequest        |
| `capnp compile` with no output          | `check module`                                         |
| `capnp eval file.capnp name -o<format>` | `eval { module; file; name; format; }`                 |

The module's `src`, its `deps`, and Cap'n Proto's own schemas replace the standard import paths (`/usr/include`, `/usr/local/include`), so `import "/capnp/c++.capnp"` and `import "/capnp/schema.capnp"` resolve without a dependency.
Every file in `src` can import the others with absolute paths such as `"/acme/todo.capnp"`.
codegen.nix generates code only for the files in `src`, not for those of its dependencies.

`generate` compiles the module into a CodeGeneratorRequest once, then runs each plugin on it in its own derivation, in the plugin's `out` directory.
This is what `capnp compile` does, so plugins behave as they do there.
Because codegen.nix runs the plugins itself, it can also pass them `args`, which `capnp compile` can't.
`syncApp` and `checkGenerated` work as they do for [Buf](../buf/README.md).
Give each `out` a directory that holds only generated code, because [`syncApp` replaces it](../buf/README.md#what-syncapp-deletes).

## Plugins

| Language               | Preset            | Plugin                                                                               |
| ---------------------- | ----------------- | ------------------------------------------------------------------------------------ |
| C++                    | `cpp`             | capnpc-c++, from the same release as the compiler                                    |
| Rust                   | `rust`            | capnpc-rust ([capnproto-rust](https://github.com/capnproto/capnproto-rust))          |
| Java                   | `java`            | capnpc-java ([capnproto-java](https://dwrensha.github.io/capnproto-java/index.html)) |
| Go                     | `go`              | capnpc-go ([go-capnp](https://github.com/capnproto/go-capnp))                        |
| TypeScript, JavaScript | `ts`, `js`, `dts` | capnpc-ts, capnpc-js, capnpc-dts ([capnp-es](https://github.com/unjs/capnp-es))      |

A preset adds the import path of its plugin's annotation schema, so a schema can `import "/go.capnp"`, `"/capnp/rust.capnp"`, or `"/capnp/java.capnp"` without a dependency.
To use those schemas with `check`, `eval`, or another plugin, add `c.schemas.go`, `c.schemas.rust`, or `c.schemas.java` to `deps`.
A raw spec is `{ package; out; args ? [ ]; importPaths ? [ ]; }`, plus `bin` to choose a binary.

The plugins have their own requirements:

- Code from capnpc-c++ only builds against the C++ runtime from the same Cap'n Proto release (`pkgs.capnproto`).
- capnpc-go needs `$Go.package` and `$Go.import` in every file.
- capnpc-java needs `$Java.package` and `$Java.outerClassname` in every file, and doesn't support interfaces.
- capnp-es turns absolute imports into broken relative ones (`/common/x.capnp` becomes `.//common/x.js`), so use relative imports within one source tree for TypeScript.
  `js` and `dts` also typecheck their output, so they fail on imports they can't resolve.

capnpc-go and capnp-es aren't in Nixpkgs, so codegen.nix builds them, and the presets use them automatically.
You can also use them directly from `pkgs.codegen.capnp.packages`.

## Development

This flake's tests are its checks, and the example has its own.
From the repository root:

```shell
nix flake check ./capnp
nix flake check ./examples/capnp
```
