"""A client for the todo API in Python, using the client ariadne-codegen
generates into ./gen. It adds a todo, completes it, lists completed todos, and
deletes it again."""

import os

from gen.todo_client import CreateTodoInput, Priority, TodoClient, TodoFields


def print_todo(todo: TodoFields) -> None:
    check = "x" if todo.completed else " "
    due = f", due {todo.due_date}" if todo.due_date else ""
    print(f"[{check}] {todo.title} ({todo.priority.value}{due})")


def main() -> None:
    url = os.environ.get("TODOS_URL", "http://127.0.0.1:4000/graphql")
    with TodoClient(url) as client:
        created = client.create_todo(
            CreateTodoInput(
                title="Write the Python client",
                priority=Priority.HIGH,
                due_date="2027-01-15",
            )
        ).create_todo
        print(f"created {created.title}")

        client.update_todo(created.id, True)

        for todo in client.list_todos(completed=True).todos:
            print_todo(todo)

        deleted = client.delete_todo(created.id).delete_todo
        print(f"deleted: {str(deleted).lower()}")


if __name__ == "__main__":
    main()
