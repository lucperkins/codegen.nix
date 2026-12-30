#!/usr/bin/env node
// A Todo API client in TypeScript, using the package that codegen.nix generates
// into ../todo-client with smithy-typescript. tsconfig.json points @acme/todos
// at its source, and esbuild bundles it with this file.
import { Priority, type TodoItem, TodoNotFound, Todos, ValidationException } from "@acme/todos";

const client = new Todos({ endpoint: process.env.TODOS_URL ?? "http://127.0.0.1:8080" });

function describe(todo: TodoItem): string {
  const due = todo.dueDate ? `, due ${todo.dueDate}` : "";
  return `[${todo.completed ? "x" : " "}] ${todo.title} (${todo.priority}${due})`;
}

const { todo } = await client.createTodo({
  title: "Try the TypeScript client",
  priority: Priority.HIGH,
  dueDate: "2027-01-15",
});
if (!todo) throw new Error("the response has no todo");
const { id } = todo;
console.log(`created ${describe(todo)}`);

const updated = await client.updateTodo({ id, completed: true });
if (updated.todo) console.log(`updated ${describe(updated.todo)}`);

const { todos = [] } = await client.listTodos({});
console.log(`listed ${todos.length} todo(s)`);
for (const todo of todos) console.log(`  ${describe(todo)}`);

await client.deleteTodo({ id });
console.log(`deleted ${id}`);

// The model's error is a class.
try {
  await client.deleteTodo({ id });
  throw new Error("expected a 404");
} catch (error) {
  if (!(error instanceof TodoNotFound)) throw error;
  console.log(`deleting again: ${error.$metadata.httpStatusCode} ${error.message}`);
}

// So is a failed constraint, which the server checks before any handler.
try {
  await client.createTodo({ title: "" });
  throw new Error("expected a validation error");
} catch (error) {
  if (!(error instanceof ValidationException)) throw error;
  console.log(`empty title: ${error.message}`);
}
