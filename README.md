# 🧬 codegen.nix

Nix expressions for a variety of schema-driven code generation tools.
Each tool has its own flake, in a subdirectory of this repo with its own README:

| Tool                                                                                                                                       | Flake                                                                              |
| ------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------- |
| <img src="https://github.com/bufbuild.png?size=40" width="20" height="20" alt="" align="center"> [Buf](https://buf.build)                  | [`codegen-buf`](https://flakehub.com/flake/lucperkins/codegen-buf)                 |
| <img src="https://github.com/capnproto.png?size=40" width="20" height="20" alt="" align="center"> [Cap'n Proto](https://capnproto.org)     | [`codegen-capnp`](https://flakehub.com/flake/lucperkins/codegen-capnp)             |
| <img src="https://github.com/flatbuffers.png?size=40" width="20" height="20" alt="" align="center"> [FlatBuffers](https://flatbuffers.dev) | [`codegen-flatbuffers`](https://flakehub.com/flake/lucperkins/codegen-flatbuffers) |
| <img src="https://github.com/graphql.png?size=40" width="20" height="20" alt="" align="center"> [GraphQL](https://graphql.org)             | [`codegen-graphql`](https://flakehub.com/flake/lucperkins/codegen-graphql)         |
| <img src="https://github.com/OAI.png?size=40" width="20" height="20" alt="" align="center"> [OpenAPI](https://www.openapis.org)            | [`codegen-openapi`](https://flakehub.com/flake/lucperkins/codegen-openapi)         |

Use a tool's flake, such as `https://flakehub.com/f/lucperkins/codegen-buf/0.1`, to depend on just that tool, or `https://flakehub.com/f/lucperkins/codegen.nix/0.1` for all of them. Either way, `lib.mkCodegen pkgs` returns one attribute per tool (`(inputs.codegen.lib.mkCodegen pkgs).buf`), and `overlays.default` adds them to `pkgs.codegen`. Each tool's overlay keeps what other tools' overlays added, so you can apply several.

## Examples

Each tool has a complete, standalone example flake, built around the same TODO domain:

- [`examples/buf`](./examples/buf): a TODO service in Go, Python, and Rust, plus a TypeScript frontend, all from one Protobuf schema.
- [`examples/capnp`](./examples/capnp): Go and Rust programs that pass a TODO list between them in Cap'n Proto.
- [`examples/flatbuffers`](./examples/flatbuffers): Go, Rust, and TypeScript programs that read each other's FlatBuffers, plus JSON conversion.
- [`examples/graphql`](./examples/graphql): a TypeScript GraphQL server, with Go, Python, and Rust clients.
- [`examples/openapi`](./examples/openapi): a Go server from an OpenAPI spec, with TypeScript, Python, and Rust clients.
