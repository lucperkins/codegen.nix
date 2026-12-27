# <img src="https://github.com/graphql.png?size=64" width="32" height="32" alt="" align="center"> codegen.nix GraphQL example: todos

One GraphQL schema, a TypeScript server, and clients in Go, Python, and Rust, with no `codegen.ts`, `genqlient.yaml`, or `[tool.ariadne-codegen]` section in a `pyproject.toml`.

- [`schema`](./schema) defines the todo API across two files: [`common.graphql`](./schema/common.graphql) has the `Priority` enum and a `Date` scalar, and [`todo.graphql`](./schema/todo.graphql) has the `Todo` type, its queries, and its mutations.
- [`operations`](./operations) has the queries and mutations the clients run, plus a fragment they share.
- [`server`](./server) implements the schema in TypeScript on Node.js with [GraphQL Yoga](https://the-guild.dev/graphql/yoga-server), using resolver types from GraphQL Code Generator.
  It keeps todos in memory.
- [`clients/go`](./clients/go) runs the operations with genqlient.
- [`clients/python`](./clients/python) runs them with ariadne-codegen.
- [`clients/rust`](./clients/rust) runs them with graphql-client.

All of the code generation is configured in [`flake.nix`](./flake.nix), using the graphql presets (`pkgs.codegen.graphql.plugins`).
Each language's generated code is committed next to the code that uses it.

## Run it

Start the server:

```shell
nix run
```

It listens on <http://127.0.0.1:4000/graphql>, which also serves GraphiQL in a browser.
Set `PORT` to use another port.

Then, in another terminal, run a client.
Each one adds a todo, marks it completed, lists the completed todos, and deletes the todo again:

```shell
nix run .#todos-client-go
nix run .#todos-client-python
nix run .#todos-client-rust
```

Set `TODOS_URL` to point a client at a server on another address.

## Change the schema

```shell
nix run .#generate   # regenerate code for every language
nix flake check      # schema, operations, breaking changes, stale generated code, every build, and the clients against the server
```

| Check                        | Does                                                                             |
| ---------------------------- | -------------------------------------------------------------------------------- |
| `schema`                     | Fails unless the schema is valid                                                 |
| `operations`                 | Fails if any operation is invalid against the schema or more than 4 levels deep  |
| `breaking`                   | Fails if the schema breaks existing clients; point `against` at your main branch |
| `generated`                  | Fails if the committed generated code is out of date                             |
| `integration`                | Starts the server on localhost and checks each client's output against it        |
| `todos-server-builds`        | Builds the server                                                                |
| `todos-client-go-builds`     | Builds the Go client                                                             |
| `todos-client-python-builds` | Builds the Python client                                                         |
| `todos-client-rust-builds`   | Builds the Rust client                                                           |
