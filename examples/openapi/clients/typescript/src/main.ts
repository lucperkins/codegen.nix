#!/usr/bin/env node
// A Todo API client in TypeScript. openapi-fetch takes the path and schema
// types that codegen.nix generates into ./api with openapi-typescript, so every
// path, parameter, and body below is type-checked against the spec.
import createClient from "openapi-fetch";

import type { components, paths } from "./api/schema.js";

type Todo = components["schemas"]["todo"];

const baseUrl = process.env.TODOS_URL ?? "http://127.0.0.1:8080";
const client = createClient<paths>({ baseUrl });

function describe(todo: Todo): string {
  const due = todo.dueDate ? `, due ${todo.dueDate}` : "";
  return `[${todo.completed ? "x" : " "}] ${todo.title} (${todo.priority}${due})`;
}

const created = await client.POST("/todos", {
  body: { title: "Try the TypeScript client", priority: "high", dueDate: "2027-01-15" },
});
if (!created.data) throw new Error(`create failed: ${created.error?.message}`);
const { id } = created.data;
console.log(`created ${describe(created.data)}`);

const updated = await client.PATCH("/todos/{id}", {
  params: { path: { id } },
  body: { completed: true },
});
if (!updated.data) throw new Error(`update failed: ${updated.error?.message}`);
console.log(`updated ${describe(updated.data)}`);

const listed = await client.GET("/todos");
if (!listed.data) throw new Error("list failed");
console.log(`listed ${listed.data.length} todo(s)`);
for (const todo of listed.data) console.log(`  ${describe(todo)}`);

const deleted = await client.DELETE("/todos/{id}", { params: { path: { id } } });
if (!deleted.response.ok) throw new Error(`delete failed: ${deleted.error?.message}`);
console.log(`deleted ${id}`);

// The spec's 404 response is typed, too.
const again = await client.DELETE("/todos/{id}", { params: { path: { id } } });
console.log(`deleting again: ${again.response.status} ${again.error?.message}`);
