"""A Todo API client in Python, using the httpx-based client package that
codegen.nix generates into ./todo_client with openapi-python-client."""

import datetime
import os

from todo_client import Client
from todo_client.api.todos import create_todo, delete_todo, list_todos, update_todo
from todo_client.models import Error, NewTodo, Priority, Todo, TodoUpdate
from todo_client.types import Unset


def describe(todo: Todo) -> str:
    due = "" if isinstance(todo.due_date, Unset) else f", due {todo.due_date.isoformat()}"
    return f"[{'x' if todo.completed else ' '}] {todo.title} ({todo.priority}{due})"


def main() -> None:
    client = Client(base_url=os.environ.get("TODOS_URL", "http://127.0.0.1:8080"))

    created = create_todo.sync(
        client=client,
        body=NewTodo(
            title="Try the Python client",
            priority=Priority.HIGH,
            due_date=datetime.date(2027, 1, 15),
        ),
    )
    if not isinstance(created, Todo):
        raise SystemExit(f"create failed: {created}")
    print(f"created {describe(created)}")

    updated = update_todo.sync(created.id, client=client, body=TodoUpdate(completed=True))
    if not isinstance(updated, Todo):
        raise SystemExit(f"update failed: {updated}")
    print(f"updated {describe(updated)}")

    todos = list_todos.sync(client=client) or []
    print(f"listed {len(todos)} todo(s)")
    for todo in todos:
        print(f"  {describe(todo)}")

    response = delete_todo.sync_detailed(created.id, client=client)
    if response.status_code != 204:
        raise SystemExit(f"delete failed: {response.status_code}")
    print(f"deleted {created.id}")

    # The spec's 404 response is parsed into the generated Error model.
    again = delete_todo.sync_detailed(created.id, client=client)
    message = again.parsed.message if isinstance(again.parsed, Error) else None
    print(f"deleting again: {again.status_code.value} {message}")


if __name__ == "__main__":
    main()
