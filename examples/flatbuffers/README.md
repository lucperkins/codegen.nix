# <img src="https://github.com/flatbuffers.png?size=80" width="40" height="40" alt="" align="texttop"> codegen.nix FlatBuffers example: todos

One FlatBuffers schema, three small programs that write and read TODO lists in its binary format, and a JSON fixture, with no Makefile, `build.rs`, or script around `flatc`.

- [`schema`](./schema) defines `acme.TodoList`, the root table, with the file identifier `TODO`.
  It includes [`common`](./common), a local module with the `Priority` enum and the `Date` struct.
- [`programs/go`](./programs/go), [`programs/rust`](./programs/rust), and [`programs/ts`](./programs/ts) each have `todos write`, which writes the same three todos to stdout as a FlatBuffer, and `todos read`, which reads one from stdin and prints it.
  Every program reads every other's output.
- [`data/todos.json`](./data/todos.json) is a todo list in JSON.
  `toBinary` converts it to a FlatBuffer, checked against the schema, like `flatc -b`, and the programs read the result.
  `toJson` converts buffers back to JSON, like `flatc -t`.

[`flake.nix`](./flake.nix) configures all of the code generation, with one `pkgs.codegen.flatbuffers.plugins` preset per language.
We commit each language's generated code next to the code that uses it.

## Run it

Pipe each program's output into another, read the JSON fixture, and convert a buffer back to JSON:

```shell
nix run
```

To run one program on its own, use its name, for example `nix run .#todos-rust -- write | nix run .#todos-go -- read`.

## Change the schema

```shell
nix run .#generate   # regenerate code for every language
nix flake check      # schema errors, breaking changes, stale generated code, every build, and interop
```

| Check            | What it does                                                                                         |
| ---------------- | ---------------------------------------------------------------------------------------------------- |
| `schema`         | Compiles every schema file, like `flatc` with no output                                              |
| `breaking`       | Checks wire compatibility with a previous version, like `flatc --conform`                            |
| `generated`      | Fails if the committed generated code differs from what `flatc` produces                             |
| `todos-*-builds` | Builds each program                                                                                  |
| `interop`        | Each program reads every program's buffer and the fixture, and each buffer converts to the same JSON |

`breaking` compares the schema against itself here.
In a real project, point `against` at your main branch, for example through a flake input.
