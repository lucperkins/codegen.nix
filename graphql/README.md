# <img src="https://github.com/graphql.png?size=80" width="40" height="40" alt="" align="texttop"> GraphQL

Part of [codegen.nix](../README.md).
You can find this flake on FlakeHub at [`lucperkins/codegen-graphql`](https://flakehub.com/flake/lucperkins/codegen-graphql).

```nix
{
  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    codegen.url = "https://flakehub.com/f/lucperkins/codegen-graphql/0.1";
  };

  outputs = inputs: {
    # Your outputs here
  };
}
```

codegen.nix generates code from [GraphQL](https://graphql.org) schemas and operations.
It runs [GraphQL Code Generator](https://the-guild.dev/graphql/codegen), [genqlient](https://github.com/Khan/genqlient), [ariadne-codegen](https://github.com/mirumee/ariadne-codegen), and [graphql-client](https://github.com/graphql-rust/graphql-client) as derivations, and writes each tool's config from Nix: `codegen.ts`, `genqlient.yaml`, and the ariadne-codegen section of `pyproject.toml`.
[GraphQL Inspector](https://the-guild.dev/graphql/inspector) validates operations and detects breaking changes.

## Usage

With the `codegen` input from the example above:

```nix
let
  g = (inputs.codegen.lib.mkCodegen pkgs).graphql;

  schema = g.schema { name = "todo"; src = ./schema; }; # every .graphql file under ./schema
  operations = g.documents { name = "web"; src = ./web/operations; };

  generated = g.generate {
    inherit schema;
    documents = operations;
    generators = [
      (g.plugins.graphqlCodegen {
        out = "web/src/gql";
        generates."client/".preset = "client";
        config.enumsAsTypes = true;
      })
      (g.plugins.genqlient { out = "cli/api"; package = "api"; config.optional = "pointer"; })
      (g.plugins.ariadneCodegen { out = "scripts"; package = "todo_client"; })
    ];
  };
in {
  apps.aarch64-darwin.generate = { type = "app"; program = pkgs.lib.getExe (g.syncApp { inherit generated; }); };
  checks.aarch64-darwin = {
    schema = g.check schema;
    operations = g.validate { inherit schema; documents = operations; maxDepth = 8; };
    breaking = g.breaking { inherit schema; against = g.schema { name = "todo"; src = "${inputs.main}/schema"; }; };
    generated = g.checkGenerated { inherit generated; src = inputs.self; };
  };
}
```

[`examples/graphql`](../examples/graphql) is a complete, standalone example flake: a TypeScript server built on `graphqlCodegen`'s resolver types, plus Go (`genqlient`), Python (`ariadneCodegen`), and Rust (`rustGraphqlClient`) clients, with a check that runs every client against the server.

| Function                                                | Tool              | Does                                                                                 |
| ------------------------------------------------------- | ----------------- | ------------------------------------------------------------------------------------ |
| `schema { name; src; }`                                 |                   | A schema file, or a directory of them, combined in path order                        |
| `documents { name; src; }`                              |                   | Operations and fragments, for client generators and `validate`                       |
| `check schema`                                          | GraphQL Inspector | Fails unless the schema is valid                                                     |
| `introspect { schema; format ? "json"; }`               | GraphQL Inspector | The schema as an introspection result, or in sorted Schema Definition Language (SDL) |
| `validate { schema; documents; maxDepth; apollo; ... }` | GraphQL Inspector | Fails if any operation is invalid against the schema                                 |
| `breaking { schema; against; rules; failOnDangerous; }` | GraphQL Inspector | Fails if `schema` breaks clients of `against`                                        |
| `diff { schema; against; format ? "markdown"; rules; }` | GraphQL Inspector | Writes the changes between two versions, in Markdown or JSON                         |
| `generate { schema; documents; generators; }`           | see below         | Generates code from the schema and operations                                        |

`breaking` and `diff` take GraphQL Inspector's diff rules by name, such as `suppressRemovalOfDeprecatedField`, `ignoreDescriptionChanges`, and `safeUnreachable`.
`failOnDangerous` also fails on dangerous changes, like adding an enum value.
`syncApp` and `checkGenerated` work as they do for [Buf](../buf/README.md).
Give each `out` a directory that holds only generated code, because [`syncApp` replaces it](../buf/README.md#what-syncapp-deletes).

## Generators

| Preset                                                            | Tool                                | Replaces                                     |
| ----------------------------------------------------------------- | ----------------------------------- | -------------------------------------------- |
| `graphqlCodegen { generates; config; package; }`                  | GraphQL Code Generator (TypeScript) | `codegen.ts`                                 |
| `genqlient { package; file ? "generated.go"; bindings; config; }` | genqlient (Go clients)              | `genqlient.yaml`                             |
| `ariadneCodegen { package; config; }`                             | ariadne-codegen (Python clients)    | `[tool.ariadne-codegen]` in `pyproject.toml` |
| `rustGraphqlClient { responseDerives; variablesDerives; args; }`  | graphql-client (Rust)               | `#[derive(GraphQLQuery)]` attributes         |

`graphqlCodegen`'s `generates` is the `generates` section of `codegen.ts`, with paths relative to `out`.
codegen.nix bundles GraphQL Code Generator with its maintained plugins and presets: typescript, typescript-operations, typescript-resolvers, typed-document-node, schema-ast, introspection, add, and the client and near-operation-file presets.
To use other plugins, pass a package that has them as `package`.
Write options for genqlient and ariadne-codegen as those tools spell them.
Every generator but `graphqlCodegen` generates code for operations, so it needs `documents`.

A raw generator is `{ out; script; packages ? [ ]; }`, where `script` is a shell snippet that reads `"$schema"` (the schema as one file) and `"$documents"` (a directory of operations) and writes files under `"$dest"`.

GraphQL Code Generator, GraphQL Inspector, genqlient, and ariadne-codegen aren't in Nixpkgs, so codegen.nix builds them and uses them automatically.
You can also use them directly from `pkgs.codegen.graphql.packages`.
There's no preset for [gqlgen](https://gqlgen.com), the Go server generator, because it loads your Go module and its dependencies, which a sandboxed build can't download.

## Development

This flake's tests are its checks, and the example has its own.
From the repository root:

```shell
nix flake check ./graphql
nix flake check ./examples/graphql
```
