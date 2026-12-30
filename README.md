# 🧬 codegen.nix

Nix functions for a variety of schema-driven code generation tools.
Replace those tools' config files with Nix and embed the codegen pipeline of your dreams in your package builds.

Each tool has its own flake in a subdirectory of this repo:

| Tool                                                                                                                                        | Flake                                  |
| ------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------- |
| <img src="https://github.com/bufbuild.png?size=40" width="20" height="20" alt="" align="texttop"> [Buf](https://buf.build)                  | [`codegen-buf`](./buf)                 |
| <img src="https://github.com/capnproto.png?size=40" width="20" height="20" alt="" align="texttop"> [Cap'n Proto](https://capnproto.org)     | [`codegen-capnp`](./capnp)             |
| <img src="https://github.com/flatbuffers.png?size=40" width="20" height="20" alt="" align="texttop"> [FlatBuffers](https://flatbuffers.dev) | [`codegen-flatbuffers`](./flatbuffers) |
| <img src="https://github.com/graphql.png?size=40" width="20" height="20" alt="" align="texttop"> [GraphQL](https://graphql.org)             | [`codegen-graphql`](./graphql)         |
| <img src="https://github.com/OAI.png?size=40" width="20" height="20" alt="" align="texttop"> [OpenAPI](https://www.openapis.org)            | [`codegen-openapi`](./openapi)         |
| <img src="https://github.com/smithy-lang.png?size=40" width="20" height="20" alt="" align="texttop"> [Smithy](https://smithy.io)            | [`codegen-smithy`](./smithy)           |

To use a tool, add its flake as an input, such as `https://flakehub.com/f/lucperkins/codegen-buf/0.1`.
`lib.mkCodegen pkgs` returns the tool as an attribute (`(inputs.codegen.lib.mkCodegen pkgs).buf`), and `overlays.default` adds it to `pkgs.codegen`.
Each tool's overlay keeps what other tools' overlays added, so you can apply several.

## Examples

Each tool has its own example flake, each of which builds a TODO-style project:

- [`examples/buf`](./examples/buf): a TODO service in Go, Python, and Rust, plus a TypeScript frontend, all from one Protobuf schema.
- [`examples/capnp`](./examples/capnp): Go and Rust programs that pass a TODO list between them in Cap'n Proto.
- [`examples/flatbuffers`](./examples/flatbuffers): Go, Rust, and TypeScript programs that read each other's FlatBuffers, plus JSON conversion.
- [`examples/graphql`](./examples/graphql): a TypeScript GraphQL server, with Go, Python, and Rust clients.
- [`examples/openapi`](./examples/openapi): a Go server from an OpenAPI spec, with TypeScript, Python, and Rust clients.
- [`examples/smithy`](./examples/smithy): a Rust server from a Smithy model, with Rust and TypeScript clients.
