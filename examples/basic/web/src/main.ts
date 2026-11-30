// Self-hosted, so the page makes no third-party requests.
import "@fontsource-variable/schibsted-grotesk";
import { timestampDate } from "@bufbuild/protobuf/wkt";
import { Code, ConnectError, createClient, type Client } from "@connectrpc/connect";
import { createConnectTransport } from "@connectrpc/connect-web";

import { Priority } from "./gen/acme/common/v1/priority_pb";
import { TodoService, type Todo } from "./gen/acme/todo/v1/todo_pb";
import type { Date as ProtoDate } from "./gen/google/type/date_pb";

type Backend = "go" | "python" | "rust";

// Ports match each service's default; see services/*/.
const backends: Record<Backend, { name: string; url: string; app: string }> = {
  go: { name: "Go", url: "http://127.0.0.1:8081", app: "todos-go" },
  python: { name: "Python", url: "http://127.0.0.1:8082", app: "todos-python" },
  rust: { name: "Rust", url: "http://127.0.0.1:8083", app: "todos-rust" },
};

const priorityNames: Record<Priority, string> = {
  [Priority.UNSPECIFIED]: "No priority",
  [Priority.LOW]: "Low",
  [Priority.MEDIUM]: "Medium",
  [Priority.HIGH]: "High",
};

const el = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const list = el<HTMLUListElement>("list");
const status = el<HTMLParagraphElement>("status");
const form = el<HTMLFormElement>("add");
const titleInput = el<HTMLInputElement>("title");
const prioritySelect = el<HTMLSelectElement>("priority");
const dueInput = el<HTMLInputElement>("due");
const endpoint = el<HTMLSpanElement>("endpoint");

let backend: Backend = "go";
let client: Client<typeof TodoService> = clientFor(backend);

function clientFor(b: Backend): Client<typeof TodoService> {
  return createClient(TodoService, createConnectTransport({ baseUrl: backends[b].url }));
}

// Explains a failure; when a backend is down, names the command that starts it.
function showError(err: unknown) {
  const { name, url, app } = backends[backend];
  status.classList.add("is-error");
  if (err instanceof ConnectError && (err.code === Code.Unavailable || err.code === Code.Unknown)) {
    const command = document.createElement("code");
    command.textContent = `nix run .#${app}`;
    status.replaceChildren(`Can't reach the ${name} backend at ${url}. Start it with `, command, ".");
    return;
  }
  status.textContent = err instanceof ConnectError ? err.rawMessage : String(err);
}

// google.type.Date <-> the "YYYY-MM-DD" value of a date input.
function parseDue(value: string): { year: number; month: number; day: number } | undefined {
  const [year, month, day] = value.split("-").map(Number);
  return year && month && day ? { year, month, day } : undefined;
}

function localDate({ year, month, day }: ProtoDate): Date {
  return new Date(year, month - 1, day);
}

// "due Fri, Dec 4", or "overdue since Fri, Dec 4" for an open todo past its date.
function dueText(todo: Todo): { text: string; overdue: boolean } | undefined {
  if (!todo.dueDate?.year || !todo.dueDate.month || !todo.dueDate.day) return undefined;
  const due = localDate(todo.dueDate);
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const overdue = !todo.completed && due < today;
  const date = due.toLocaleDateString([], { weekday: "short", month: "short", day: "numeric" });
  return { text: overdue ? `overdue since ${date}` : `due ${date}`, overdue };
}

async function run(action: () => Promise<void>) {
  try {
    await action();
    status.replaceChildren();
    status.classList.remove("is-error");
  } catch (err) {
    showError(err);
  }
}

function render(todos: Todo[]) {
  list.replaceChildren(
    ...todos.map((todo) => {
      const item = document.createElement("li");
      item.className = "todo";
      item.dataset.priority = String(todo.priority);
      item.classList.toggle("is-done", todo.completed);

      const toggle = document.createElement("input");
      toggle.type = "checkbox";
      toggle.className = "todo-toggle";
      toggle.id = `todo-${todo.id}`;
      toggle.checked = todo.completed;
      toggle.addEventListener("change", () =>
        run(async () => {
          await client.updateTodo({ id: todo.id, completed: toggle.checked });
          await refresh();
        }),
      );

      const label = document.createElement("label");
      label.className = "todo-title";
      label.htmlFor = toggle.id;
      label.textContent = todo.title;

      const meta = document.createElement("span");
      meta.className = "todo-meta";
      meta.append(priorityNames[todo.priority]);
      const due = dueText(todo);
      if (due) {
        const dueSpan = document.createElement("span");
        dueSpan.className = due.overdue ? "todo-due is-overdue" : "todo-due";
        dueSpan.textContent = due.text;
        meta.append(", ", dueSpan);
      }
      const created = todo.createdAt ? timestampDate(todo.createdAt) : undefined;
      if (created) {
        meta.append(`, added ${created.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" })}`);
      }

      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "todo-delete";
      remove.textContent = "Delete";
      remove.setAttribute("aria-label", `Delete “${todo.title}”`);
      remove.addEventListener("click", () => {
        if (!confirm(`Delete “${todo.title}”? This can't be undone.`)) return;
        void run(async () => {
          await client.deleteTodo({ id: todo.id });
          await refresh();
        });
      });

      item.append(toggle, label, meta, remove);
      return item;
    }),
  );

  if (todos.length === 0) {
    const empty = document.createElement("li");
    empty.className = "empty";
    empty.textContent = `Nothing on the ${backends[backend].name} list yet. Add a todo above.`;
    list.append(empty);
  }
}

async function refresh() {
  const { todos } = await client.listTodos({});
  render(todos);
}

function selectBackend(b: Backend) {
  backend = b;
  client = clientFor(b);
  document.body.dataset.backend = b;
  endpoint.textContent = backends[b].url.replace("http://", "");
  list.replaceChildren();
  void run(refresh);
}

for (const radio of document.querySelectorAll<HTMLInputElement>('input[name="backend"]')) {
  radio.addEventListener("change", () => selectBackend(radio.value as Backend));
}

form.addEventListener("submit", (event) => {
  event.preventDefault();
  const title = titleInput.value.trim();
  if (!title) return;
  void run(async () => {
    await client.createTodo({
      title,
      priority: Number(prioritySelect.value) as Priority,
      dueDate: parseDue(dueInput.value),
    });
    titleInput.value = "";
    dueInput.value = "";
    await refresh();
  });
});

selectBackend(backend);
