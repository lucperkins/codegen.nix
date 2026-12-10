// The server's in-memory store. Resolvers return these records, and the Todo
// resolvers in main.ts turn them into the schema's Todo type (see `mappers`
// in flake.nix).

import { randomBytes } from "node:crypto";

import type { CreateTodoInput, Priority } from "./gen/resolvers.js";

export interface TodoRecord {
  id: string;
  title: string;
  completed: boolean;
  priority: Priority;
  createdAt: Date;
  dueDate: string | null;
}

// Keeps todos in memory, in creation order.
export class TodoStore {
  #todos = new Map<string, TodoRecord>();

  list(completed?: boolean | null): TodoRecord[] {
    const todos = [...this.#todos.values()];
    return completed == null ? todos : todos.filter((t) => t.completed === completed);
  }

  get(id: string): TodoRecord | undefined {
    return this.#todos.get(id);
  }

  create(input: CreateTodoInput): TodoRecord {
    const todo: TodoRecord = {
      id: randomBytes(8).toString("hex"),
      title: input.title,
      completed: false,
      priority: input.priority ?? "MEDIUM",
      createdAt: new Date(),
      dueDate: input.dueDate ?? null,
    };
    this.#todos.set(todo.id, todo);
    return todo;
  }

  delete(id: string): boolean {
    return this.#todos.delete(id);
  }
}
