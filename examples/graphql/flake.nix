{
  description = "A codegen.nix GraphQL example: a TODO API server in TypeScript, with clients in Go, Python, and Rust, all from one GraphQL schema";

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1";
    # Just the graphql tool. Outside this repo, use e.g.
    # "https://flakehub.com/f/lucperkins/codegen-graphql/0.1", or
    # "https://flakehub.com/f/lucperkins/codegen.nix/0.1" for every tool.
    codegen = {
      url = "path:../../graphql";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-schemas.follows = "flake-schemas";
    };
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/0";
  };

  outputs =
    inputs:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forEachSupportedSystem =
        f:
        inputs.nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import inputs.nixpkgs {
              inherit system;
              overlays = [
                # Adds `pkgs.codegen`.
                inputs.codegen.overlays.default
                # Adds `pkgs.todos`.
                inputs.self.overlays.default
              ];
            };
          }
        );

      # This flake lives in a subdirectory of the codegen.nix repo, so the app
      # that writes to the working tree needs to know where it is. Omit at a
      # repo root.
      subdir = "examples/graphql";

      app = program: {
        type = "app";
        inherit program;
      };
    in
    {
      # Declaring `schemas` replaces Determinate Nix's defaults, so include the
      # defaults for the outputs this flake has.
      schemas = {
        inherit (inputs.flake-schemas.exportedSchemas)
          apps
          checks
          formatter
          overlays
          packages
          schemas
          ;
      };

      # Adds `pkgs.todos`: this project's schemas, generated code, and programs.
      overlays.default = final: _prev: {
        todos =
          let
            inherit (final.codegen) graphql;

            # The schema: every .graphql file under ./schema, combined in path
            # order. In a real project, a schema you don't own could come from a
            # flake input instead, e.g. `src = "${inputs.api}/schema";`.
            schema = graphql.schema {
              name = "todo";
              src = ./schema;
            };

            # The operations the clients run: the `documents` that codegen.ts,
            # genqlient.yaml, and pyproject.toml would each point to.
            operations = graphql.documents {
              name = "todo";
              src = ./operations;
            };

            # codegen.ts, genqlient.yaml, and the [tool.ariadne-codegen] section
            # of pyproject.toml, in one place. Each language's generated code
            # lives next to the code that uses it.
            generated = graphql.generate {
              inherit schema;
              documents = operations;
              generators = with graphql.plugins; [
                # TypeScript (codegen.ts): resolver types for the server, plus
                # the schema as one file, which the server serves.
                (graphqlCodegen {
                  out = "server/src/gen";
                  generates = {
                    "resolvers.ts".plugins = [
                      "typescript"
                      "typescript-resolvers"
                    ];
                    "schema.graphql".plugins = [ "schema-ast" ];
                  };
                  config = {
                    scalars.Date = "string";
                    enumsAsTypes = true;
                    # The resolvers return the store's records, whose createdAt
                    # is a JS Date; the Todo resolvers turn them into Todos.
                    mappers.Todo = "../store.js#TodoRecord";
                    useTypeImports = true;
                  };
                })

                # Go (genqlient.yaml): a function per operation.
                (genqlient {
                  out = "clients/go/api";
                  package = "api";
                  bindings.Date.type = "string";
                  config.optional = "pointer";
                })

                # Python (pyproject.toml): pydantic models and a client class
                # with a method per operation.
                (ariadneCodegen {
                  out = "clients/python/gen";
                  package = "todo_client";
                  config = {
                    client_name = "TodoClient";
                    async_client = false;
                    scalars.Date.type = "str";
                  };
                })

                # Rust (#[derive(GraphQLQuery)]): a module per operation, in one
                # file per operations file. graphql-client only sees one file at
                # a time, so the operations and the fragment they use share
                # ./operations/todos.graphql.
                (rustGraphqlClient {
                  out = "clients/rust/src/gen";
                  responseDerives = [ "Debug" ];
                  # Where the Rust types for custom scalars (Date) are.
                  args = [
                    "--custom-scalars-module"
                    "crate::scalars"
                  ];
                })
              ];
            };

            server = final.callPackage ./server { };
            clients = {
              todos-client-go = final.callPackage ./clients/go { };
              todos-client-python = final.callPackage ./clients/python { };
              todos-client-rust = final.callPackage ./clients/rust { };
            };
          in
          {
            inherit
              schema
              operations
              generated
              server
              clients
              ;
            packages = clients // {
              todos-server = server;
            };
          };
      };

      packages = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        p.packages
        // {
          inherit (p) generated;
          # The schema as an introspection result, for tools that want one.
          introspection = pkgs.codegen.graphql.introspect { inherit (p) schema; };
        }
      );

      apps = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        {
          # The server: nix run
          default = app (pkgs.lib.getExe p.server);

          # `graphql-codegen`, `genqlient`, `ariadne-codegen client`, and
          # `graphql-client generate`: nix run .#generate
          generate = app (
            pkgs.lib.getExe (
              pkgs.codegen.graphql.syncApp {
                inherit (p) generated;
                inherit subdir;
              }
            )
          );
        }
        // pkgs.lib.mapAttrs (_: drv: app (pkgs.lib.getExe drv)) p.packages
      );

      checks = forEachSupportedSystem (
        { pkgs, ... }:
        let
          p = pkgs.todos;
        in
        {
          # Nix files are formatted with nixfmt (`nix fmt` fixes them).
          nix-format =
            pkgs.runCommand "nix-format"
              {
                src = pkgs.lib.sources.sourceFilesBySuffices ./. [ ".nix" ];
                nativeBuildInputs = [ pkgs.nixfmt ];
              }
              ''
                find "$src" -name '*.nix' -print0 | xargs -0 nixfmt --check
                touch "$out"
              '';

          # The schema is valid: `graphql-inspector introspect`.
          schema = pkgs.codegen.graphql.check p.schema;

          # Every operation is valid against the schema and at most 4 levels
          # deep: `graphql-inspector validate`.
          operations = pkgs.codegen.graphql.validate {
            inherit (p) schema;
            documents = p.operations;
            maxDepth = 4;
          };

          # No change breaks existing clients: `graphql-inspector diff`. In a
          # real project, check against your main branch, e.g.
          # against = pkgs.codegen.graphql.schema { name = "todo"; src = "${inputs.main}/schema"; };
          breaking = pkgs.codegen.graphql.breaking {
            inherit (p) schema;
            against = p.schema;
          };

          # The committed generated code is up to date.
          generated = pkgs.codegen.graphql.checkGenerated {
            inherit (p) generated;
            src = inputs.self;
          };

          # Starts the server on localhost inside the build sandbox and runs
          # every client against it.
          integration = pkgs.callPackage ./integration.nix { inherit (p) server clients; };
        }
        // pkgs.lib.mapAttrs' (n: v: pkgs.lib.nameValuePair "${n}-builds" v) p.packages
      );

      formatter = forEachSupportedSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
    };
}
