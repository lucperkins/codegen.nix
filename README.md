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

## Example

[`examples/basic`](./examples/basic) is a complete, standalone example flake: a TODO service implemented in Go, Python, and Rust, plus a TypeScript frontend, all generated from one Protobuf schema with the [`buf`](./buf) tool.

## Development

Each tool's tests are checks in its own flake. The root flake's checks cover the Nix code: nixfmt formatting, deadnix, and statix. Code that every tool shares lives in `lib/`.

```shell
nix flake check ./buf
nix flake check ./capnp
nix flake check ./flatbuffers
nix flake check ./graphql
nix flake check ./openapi
nix flake check ./examples/basic
```

The tool flakes pin the same Nixpkgs as the root flake. After `nix flake update` at the root, update them too (`nix flake update --flake ./buf`, and the same for `./capnp`, `./flatbuffers`, `./graphql`, and `./openapi`).
