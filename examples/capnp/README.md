# <img src="https://github.com/capnproto.png?size=80" width="40" height="40" alt="" align="texttop"> codegen.nix Cap'n Proto example: todos

One Cap'n Proto schema and two programs that pass a TODO list between Go and Rust, with no Makefile or `build.rs` scripting `capnp compile`.

- [`schema`](./schema) defines `TodoList` and a `sampleTodos` constant.
  It imports [`common`](./common), a local module with `Priority` and `Date`.
- [`go`](./go) is `todos-write`, which writes a `TodoList` message to stdout with go-capnp.
- [`rust`](./rust) is `todos-read`, which reads a `TodoList` message from stdin with capnproto-rust and prints it.

[`flake.nix`](./flake.nix) configures all of the code generation.
Plugins come from the Cap'n Proto presets (`pkgs.codegen.capnp.plugins`), which use Nixpkgs where it has a plugin and codegen.nix's own pinned builds where it doesn't.
We commit each language's generated code next to the code that uses it.

## Run it

Pipe the Go program into the Rust program:

```shell
nix run
```

With no arguments, `todos-write` writes the `sampleTodos` constant from the schema, which capnpc-go compiles into the Go code.
Each argument is a todo instead, optionally prefixed with its priority:

```shell
nix run . -- "high:Fix the build" "Water the plants"
```

To run one program on its own, use its name, for example `nix run .#todos-go > todos.bin`.
`nix build .#sample` evaluates `sampleTodos` into a binary message with `capnp eval`, which `todos-read` also reads.

## Change the schema

```shell
nix run .#generate   # regenerate code for every language
nix flake check      # schema errors, stale generated code, every build, and Go-to-Rust round trips
```
