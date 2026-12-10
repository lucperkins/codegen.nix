#!/usr/bin/env node
// A GraphQL server for the todo schema, using GraphQL Yoga, the resolver
// types codegen.nix generates into ./gen/resolvers.ts, and the schema it
// writes to ./gen/schema.graphql.

import { readFileSync } from "node:fs";
import { createServer } from "node:http";

import { GraphQLError, GraphQLScalarType, Kind } from "graphql";
import { createSchema, createYoga } from "graphql-yoga";

import type { Resolvers } from "./gen/resolvers.js";
import { TodoStore } from "./store.js";

const typeDefs = readFileSync(new URL("../src/gen/schema.graphql", import.meta.url), "utf8");

// The Date scalar: a calendar date as YYYY-MM-DD.
const datePattern = /^\d{4}-\d{2}-\d{2}$/;
const parseDate = (value: unknown): string => {
  if (typeof value !== "string" || !datePattern.test(value)) {
    throw new GraphQLError(`Date must be a YYYY-MM-DD string, got ${JSON.stringify(value)}`);
  }
  return value;
};
const DateScalar = new GraphQLScalarType<string, string>({
  name: "Date",
  serialize: parseDate,
  parseValue: parseDate,
  parseLiteral: (ast) => parseDate(ast.kind === Kind.STRING ? ast.value : undefined),
});

const store = new TodoStore();

const notFound = (id: string) =>
  new GraphQLError(`no todo with id ${id}`, { extensions: { code: "NOT_FOUND" } });

const resolvers: Resolvers = {
  Date: DateScalar,
  Query: {
    todos: (_, { completed }) => store.list(completed),
    todo: (_, { id }) => store.get(id) ?? null,
  },
  Mutation: {
    createTodo: (_, { input }) => {
      const title = input.title.trim();
      if (!title) {
        throw new GraphQLError("title must not be empty", { extensions: { code: "BAD_USER_INPUT" } });
      }
      return store.create({ ...input, title });
    },
    updateTodo: (_, { id, completed }) => {
      const todo = store.get(id);
      if (!todo) throw notFound(id);
      todo.completed = completed;
      return todo;
    },
    deleteTodo: (_, { id }) => store.delete(id),
  },
  Todo: {
    createdAt: (todo) => todo.createdAt.toISOString(),
  },
};

const yoga = createYoga({
  schema: createSchema({ typeDefs, resolvers }),
  // Yoga logs every request at debug level; keep the output to startup.
  logging: "warn",
});

const port = Number(process.env.PORT ?? "4000");
const server = createServer(yoga);
server.listen(port, "127.0.0.1", () => {
  const address = server.address();
  const actual = typeof address === "object" && address ? address.port : port;
  console.log(`todos-server listening on http://127.0.0.1:${actual}${yoga.graphqlEndpoint}`);
});
