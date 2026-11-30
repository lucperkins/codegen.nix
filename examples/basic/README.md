# nuf example: todos

One Protobuf schema, three interchangeable backends, and a web frontend, with no `buf.yaml`, `buf.gen.yaml`, or `buf.lock`.

- [`proto`](./proto) defines `acme.todo.v1.TodoService`. It has two dependencies: [`common`](./common), a local module, and `google/type/date.proto` from [googleapis](https://buf.build/googleapis/googleapis), fetched from the Buf Schema Registry with `fetchBsr` and pinned by commit and hash in `flake.nix`.
- [`services/go`](./services/go) implements it with connect-go.
- [`services/python`](./services/python) implements it with connect-python.
- [`services/rust`](./services/rust) implements it with connect-rust and buffa.
- [`web`](./web) is a TypeScript frontend built on connect-es that can talk to any of the three.

All of the code generation is configured in [`flake.nix`](./flake.nix). Plugins come from nuf's presets (`pkgs.nuf.plugins`), which use Nixpkgs where it has a plugin and nuf's own pinned builds where it doesn't. Each language's generated code is committed next to the code that uses it.

## Run it

Start all three backends and the web frontend together as a [process-compose](https://github.com/F1bonacc1/process-compose) process tree, defined with [Up](https://github.com/DeterminateSystems/up):

```shell
nix run
```

Then open http://127.0.0.1:8080. The frontend starts once every backend answers its readiness probe.

| Process        | Address               |
| -------------- | --------------------- |
| `todos-go`     | http://127.0.0.1:8081 |
| `todos-python` | http://127.0.0.1:8082 |
| `todos-rust`   | http://127.0.0.1:8083 |
| `todos-web`    | http://127.0.0.1:8080 |

Each backend keeps its own list in memory, so switching backends in the page switches lists. To run one process on its own, use its name, e.g. `nix run .#todos-go`.

## Change the schema

```shell
nix run .#generate   # regenerate code for every language
nix fmt              # format the .proto files
nix run .#push -- --dry-run  # check what `nix run .#push` would push to the BSR
nix flake check      # lint, format, breaking changes, stale generated code, and every build
```

The modules' BSR names (`buf.build/acme/...`) are placeholders. Change them to your own organization before pushing for real.
