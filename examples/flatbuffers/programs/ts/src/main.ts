#!/usr/bin/env node
// Writes a TodoList FlatBuffer to stdout (`todos write`), or reads one from
// stdin and prints it (`todos read`), using the code codegen.nix generates
// into ./gen.

import * as flatbuffers from "flatbuffers";

import { acme } from "./gen/todo.js";

const { Todo, TodoList } = acme;
const { Date, Priority } = acme.common;

interface Item {
  id: string;
  title: string;
  completed: boolean;
  priority: acme.common.Priority;
  createdAt: bigint;
  dueDate?: [year: number, month: number, day: number];
}

// The same list as every other `write` in this example, so their buffers
// decode to the same JSON.
const items: Item[] = [
  {
    id: "1",
    title: "Write the schema",
    completed: true,
    priority: Priority.High,
    createdAt: 1765324800n,
    dueDate: [2026, 12, 1],
  },
  {
    id: "2",
    title: "Generate code for every language",
    completed: true,
    priority: Priority.Medium,
    createdAt: 1765411200n,
  },
  {
    id: "3",
    title: "Ship it",
    completed: false,
    priority: Priority.Low,
    createdAt: 1765497600n,
    dueDate: [2026, 12, 24],
  },
];

function write(): void {
  const b = new flatbuffers.Builder();
  const todos = items.map((item) => {
    const id = b.createString(item.id);
    const title = b.createString(item.title);
    Todo.startTodo(b);
    Todo.addId(b, id);
    Todo.addTitle(b, title);
    Todo.addCompleted(b, item.completed);
    Todo.addPriority(b, item.priority);
    Todo.addCreatedAt(b, item.createdAt);
    if (item.dueDate) {
      // Structs are written inline, while the table is in progress.
      Todo.addDueDate(b, Date.createDate(b, ...item.dueDate));
    }
    return Todo.endTodo(b);
  });
  const list = TodoList.createTodoList(b, TodoList.createTodosVector(b, todos));
  TodoList.finishTodoListBuffer(b, list);
  process.stdout.write(b.asUint8Array());
}

async function read(): Promise<void> {
  const chunks: Buffer[] = [];
  for await (const chunk of process.stdin) {
    chunks.push(chunk as Buffer);
  }
  const bb = new flatbuffers.ByteBuffer(new Uint8Array(Buffer.concat(chunks)));
  if (!TodoList.bufferHasIdentifier(bb)) {
    throw new Error('stdin isn\'t a TodoList buffer (no "TODO" identifier)');
  }
  const list = TodoList.getRootAsTodoList(bb);
  const lines = [`${list.todosLength()} todos`];
  for (let i = 0; i < list.todosLength(); i++) {
    const todo = list.todos(i)!;
    const check = todo.completed() ? "x" : " ";
    const priority =
      Priority[todo.priority()] ?? `Priority(${todo.priority()})`;
    const d = todo.dueDate();
    const pad = (n: number, width: number) => String(n).padStart(width, "0");
    const due = d
      ? `, due ${pad(d.year(), 4)}-${pad(d.month(), 2)}-${pad(d.day(), 2)}`
      : "";
    lines.push(`[${check}] ${todo.id()} ${todo.title()} (${priority}${due})`);
  }
  process.stdout.write(lines.join("\n") + "\n");
}

const command = process.argv.slice(2).join(" ");
try {
  if (command === "write") {
    write();
  } else if (command === "read") {
    await read();
  } else {
    throw new Error("usage: todos write | todos read");
  }
} catch (e) {
  console.error(`todos: ${e instanceof Error ? e.message : e}`);
  process.exit(1);
}
