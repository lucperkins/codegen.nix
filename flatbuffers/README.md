# <img src="https://github.com/flatbuffers.png?size=80" width="40" height="40" alt="" align="texttop"> FlatBuffers

Part of [codegen.nix](../README.md).
You can find this flake on FlakeHub at [`lucperkins/codegen-flatbuffers`](https://flakehub.com/flake/lucperkins/codegen-flatbuffers).

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-flatbuffers/0.1";
  };

  outputs = inputs: {
    # Your outputs here
  };
}
```

Like [Cap'n Proto](../capnp/README.md), [FlatBuffers](https://flatbuffers.dev) has no config file.
Projects usually script [`flatc`](https://flatbuffers.dev/flatc/) instead, with `-I` include paths, one flag per language, and `-o`, in a Makefile, CMake, or `build.rs`.
codegen.nix replaces that script with Nix values, as it does for Cap'n Proto.

## Usage

With the `codegen` input from the example above:

```nix
let
  fb = (inputs.codegen.lib.mkCodegen pkgs).flatbuffers;

  common = fb.module { name = "common"; src = ./common; };
  schema = fb.module { name = "acme"; src = ./schema; deps = [ common ]; };

  generated = fb.generate {
    module = schema;
    plugins = [
      (fb.plugins.cpp { out = "gen/cpp"; args = [ "--gen-object-api" ]; })
      (fb.plugins.go { out = "gen/go"; })
      (fb.plugins.ts { out = "web/src/gen"; })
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

[`examples/flatbuffers`](../examples/flatbuffers) is a complete, standalone example flake: Go, Rust, and TypeScript programs that write and read each other's TODO lists.
It also uses `toBinary` and `toJson` to convert a JSON fixture and the programs' output.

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

codegen.nix generates code only for the files in `src`, not for those of its dependencies.
The exception is `ts`, which passes `--gen-all`: flatc's TypeScript entry points re-export the dependencies' files, which would otherwise be missing.

`syncApp` and `checkGenerated` work as they do for [Buf](../buf/README.md).
Give each `out` a directory that holds only generated code, because [`syncApp` replaces it](../buf/README.md#what-syncapp-deletes).

`breaking` runs `flatc --conform` on each schema file that exists in both versions, paired by path.
`against` is a module, such as one from a flake input pinned to your main branch, or the output of `schema`.
flatc checks wire compatibility.
A changed field type, a removed or reordered field, or a changed enum base type fails.
Renames, deprecations, removed enum values, and removed tables or files pass.

## Plugins

flatc has every code generator built in, so each preset is flatc's flag for that language: `cpp`, `csharp`, `dart`, `go`, `java`, `kotlin`, `kotlinKmp`, `lobster`, `lua`, `nim`, `php`, `python`, `rust`, `swift`, `ts`, and `jsonschema`.
Each takes `out` and `args`, extra flatc flags such as `--gen-object-api`.
A raw spec is `{ out; args; }`.

| Layout                             | Languages                                | Example            |
| ---------------------------------- | ---------------------------------------- | ------------------ |
| By namespace                       | Go, Java, Kotlin, C#, Python, TypeScript | `acme/Todo.go`     |
| One file per schema file, in `out` | C++, Rust, Swift, Dart, and the rest     | `todo_generated.h` |

For the second group, schema files in different directories need different names.
`jsonschema` needs a `root_type` in every file, so limit the module with `files` to those that have one.

## Development

This flake's tests are its checks, and the example has its own.
From the repository root:

```shell
nix flake check ./flatbuffers
nix flake check ./examples/flatbuffers
```
