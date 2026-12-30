# <img src="https://github.com/smithy-lang.png?size=80" width="40" height="40" alt="" align="texttop"> codegen.nix Smithy example: todos

One Smithy model, a Rust server, clients in Rust and TypeScript, and an OpenAPI spec, with no `smithy-build.json`.

- [`model/todo`](./model/todo) defines the Todo service, and [`model/common`](./model/common) holds shapes that other services could share.
- [`server`](./server) implements the service in Rust, on a server crate from smithy-rs.
  It keeps todos in memory.
- [`clients/rust`](./clients/rust) calls it with a client crate from smithy-rs.
- [`clients/typescript`](./clients/typescript) calls it from Node with a client package from smithy-typescript.
- [`openapi`](./openapi) holds the same API as an OpenAPI spec.

[`flake.nix`](./flake.nix) configures all of the code generation, linting, and breaking change detection, with the plugin presets in `pkgs.codegen.smithy.plugins`.
We commit each plugin's output next to the code that uses it.

## Run it

Start the server:

```shell
nix run
```

It listens on <http://127.0.0.1:8080>, or on the port in `PORT`.
In another terminal, run either of the clients against it:

```shell
nix run .#todos-rust
nix run .#todos-typescript
```

Each client creates a todo, marks it completed, lists every todo, and deletes the one it created.
Then it tries to delete the todo again and to create one with an empty title, to show the errors in the model.
Set `TODOS_URL` to point a client at a server somewhere else.

| Output                      | What it is                             |
| --------------------------- | -------------------------------------- |
| `packages.todos-server`     | The Rust server                        |
| `packages.todos-rust`       | The Rust client                        |
| `packages.todos-typescript` | The TypeScript client                  |
| `packages.ast`              | The model as one JSON document         |
| `packages.generated`        | Everything `nix run .#generate` writes |

## Change the model

```shell
nix run .#generate   # regenerate code for every language
nix flake check      # validate, format, lint, breaking changes, stale generated code, builds, and integration
```

`nix flake check` also builds each package and runs the `integration` check, which starts the server inside the build sandbox and runs every client against it.
A change to the model that the server or a client doesn't keep up with fails there.

The `breaking` check compares the model with itself, so it always passes.
In a real project, compare with your main branch instead (`flake.nix` shows how).
