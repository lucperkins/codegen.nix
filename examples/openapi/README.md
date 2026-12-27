# <img src="https://github.com/OAI.png?size=64" width="32" height="32" alt="" align="center"> codegen.nix OpenAPI example: todos

One OpenAPI spec, a Go server, and clients in TypeScript, Python, and Rust, with no `oapi-codegen.yaml`, openapi-generator config, `.openapi-generator-ignore`, openapi-python-client config, or `.spectral.yaml`.

- [`api`](./api) defines the Todo API.
  [`openapi.yaml`](./api/openapi.yaml) holds the paths, and each schema is its own file under [`api/schemas`](./api/schemas), joined with relative `$ref`s.
- [`server`](./server) implements it in Go, on oapi-codegen's models, `net/http` server, and strict server interface.
  It keeps todos in memory.
- [`clients/typescript`](./clients/typescript) calls it from Node with [openapi-fetch](https://openapi-ts.dev/openapi-fetch/), typed by openapi-typescript.
- [`clients/python`](./clients/python) calls it with a client package from openapi-python-client.
- [`clients/rust`](./clients/rust) calls it with a client crate from openapi-generator's `rust` generator.

All of the code generation, linting, and breaking-change detection is configured in [`flake.nix`](./flake.nix), with the generator presets in `pkgs.codegen.openapi.plugins`.
Each generator runs on the same bundled spec, and its output is committed next to the code that uses it.

## Run it

Start the server:

```shell
nix run
```

It listens on <http://127.0.0.1:8080>, or on the port in `PORT`.
In another terminal, run any of the clients against it:

```shell
nix run .#todos-typescript
nix run .#todos-python
nix run .#todos-rust
```

Each client creates a todo, marks it completed, lists every todo, and deletes the one it created.
Set `TODOS_URL` to point a client at a server somewhere else.

| Output                      | What it is                                     |
| --------------------------- | ---------------------------------------------- |
| `packages.todos-server`     | The Go server                                  |
| `packages.todos-typescript` | The TypeScript client                          |
| `packages.todos-python`     | The Python client                              |
| `packages.todos-rust`       | The Rust client                                |
| `packages.bundle`           | The spec as one file, as the generators see it |
| `packages.changelog`        | What changed in the spec, as Markdown          |
| `packages.generated`        | Everything `nix run .#generate` writes         |

## Change the spec

```shell
nix run .#generate   # regenerate code for every language
nix flake check      # validate, lint, breaking changes, stale generated code, builds, and integration
```

`nix flake check` also builds each package and runs the `integration` check, which starts the server inside the build sandbox and runs every client against it.
A change to the spec that the server or a client doesn't keep up with fails there.

The `breaking` check and the `changelog` package compare the spec with itself, so they always pass and the changelog is empty.
In a real project, compare with your main branch instead; `flake.nix` shows how.
