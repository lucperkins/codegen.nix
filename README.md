# codegen.nix

Schema-driven code generation tools, configured with Nix instead of their own config files.

Each tool is its own flake, in a subdirectory of this repo with its own README:

| Tool                           | Flake                                           | Replaces                                                     |
| ------------------------------ | ----------------------------------------------- | ------------------------------------------------------------ |
| [`buf`](./buf)                 | `github:lucperkins/codegen.nix?dir=buf`         | `buf.yaml`, `buf.gen.yaml`, and `buf.lock`                   |
| [`capnp`](./capnp)             | `github:lucperkins/codegen.nix?dir=capnp`       | scripted `capnp compile` invocations for Cap'n Proto         |
| [`flatbuffers`](./flatbuffers) | `github:lucperkins/codegen.nix?dir=flatbuffers` | scripted `flatc` invocations for FlatBuffers                 |
| [`graphql`](./graphql)         | `github:lucperkins/codegen.nix?dir=graphql`     | `codegen.ts` and other GraphQL generators' config files      |
| [`openapi`](./openapi)         | `github:lucperkins/codegen.nix?dir=openapi`     | config files for OpenAPI generators, linters, and diff tools |

Use a tool's flake to depend on just that tool, or `github:lucperkins/codegen.nix` for all of them. Either way, `lib.mkCodegen pkgs` returns one attribute per tool (`(inputs.codegen.lib.mkCodegen pkgs).buf`), and `overlays.default` adds them to `pkgs.codegen`. Each tool's overlay keeps what other tools' overlays added, so you can apply several.

## Examples

Each tool has a complete, standalone example flake, built around the same TODO domain:

- [`examples/buf`](./examples/buf): a TODO service in Go, Python, and Rust, plus a TypeScript frontend, all from one Protobuf schema.
- [`examples/capnp`](./examples/capnp): Go and Rust programs that pass a TODO list between them in Cap'n Proto.
- [`examples/flatbuffers`](./examples/flatbuffers): Go, Rust, and TypeScript programs that read each other's FlatBuffers, plus JSON conversion.
- [`examples/graphql`](./examples/graphql): a TypeScript GraphQL server, with Go, Python, and Rust clients.
- [`examples/openapi`](./examples/openapi): a Go server from an OpenAPI spec, with TypeScript, Python, and Rust clients.

## Development

Each tool's tests are checks in its own flake. The root flake's checks cover the Nix code: nixfmt formatting, deadnix, and statix. Each tool's flake is self-contained, so each has its own `lib/common.nix` with the helpers it uses.

```shell
nix flake check ./buf
nix flake check ./capnp
nix flake check ./flatbuffers
nix flake check ./graphql
nix flake check ./openapi
nix flake check ./examples/buf
nix flake check ./examples/capnp
nix flake check ./examples/flatbuffers
nix flake check ./examples/graphql
nix flake check ./examples/openapi
```

The tool flakes pin the same Nixpkgs as the root flake. After `nix flake update` at the root, update them too (`nix flake update --flake ./buf`, and the same for `./capnp`, `./flatbuffers`, `./graphql`, and `./openapi`).

## License

[MIT](./LICENSE)
