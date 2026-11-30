"""A TodoService backend in Python, using connect-python and the code codegen.nix
generates into ./gen."""

import os
import secrets

import uvicorn
from connectrpc.code import Code
from connectrpc.errors import ConnectError
from protobuf.wkt.google.protobuf.timestamp_pb import Timestamp

from gen.acme.todo.v1.todo_connect import TodoServiceASGIApplication
from gen.acme.todo.v1.todo_pb import (
    CreateTodoRequest,
    CreateTodoResponse,
    DeleteTodoRequest,
    DeleteTodoResponse,
    ListTodosRequest,
    ListTodosResponse,
    Todo,
    UpdateTodoRequest,
    UpdateTodoResponse,
)


class TodoServer:
    """Keeps todos in memory, in creation order."""

    def __init__(self) -> None:
        self._todos: dict[str, Todo] = {}

    async def list_todos(self, request: ListTodosRequest, ctx, /) -> ListTodosResponse:
        return ListTodosResponse(todos=list(self._todos.values()))

    async def create_todo(self, request: CreateTodoRequest, ctx, /) -> CreateTodoResponse:
        title = request.title.strip()
        if not title:
            raise ConnectError(Code.INVALID_ARGUMENT, "title must not be empty")
        todo = Todo(
            id=secrets.token_hex(8),
            title=title,
            priority=request.priority,
            created_at=Timestamp.now(),
            due_date=request.due_date,
        )
        self._todos[todo.id] = todo
        return CreateTodoResponse(todo=todo)

    async def update_todo(self, request: UpdateTodoRequest, ctx, /) -> UpdateTodoResponse:
        todo = self._find(request.id)
        todo.completed = request.completed
        return UpdateTodoResponse(todo=todo)

    async def delete_todo(self, request: DeleteTodoRequest, ctx, /) -> DeleteTodoResponse:
        self._find(request.id)
        del self._todos[request.id]
        return DeleteTodoResponse()

    def _find(self, todo_id: str) -> Todo:
        todo = self._todos.get(todo_id)
        if todo is None:
            raise ConnectError(Code.NOT_FOUND, f"no todo with id {todo_id}")
        return todo


CORS_HEADERS = [
    (b"access-control-allow-origin", b"*"),
    (b"access-control-allow-methods", b"GET, POST, OPTIONS"),
    (
        b"access-control-allow-headers",
        b"Content-Type, Connect-Protocol-Version, Connect-Timeout-Ms, X-User-Agent",
    ),
    (b"access-control-expose-headers", b"Grpc-Status, Grpc-Message, Grpc-Status-Details-Bin"),
]


ROOT_NOTE = (
    b"This is the Python TodoService backend. It serves a Connect API, not web pages. For the web frontend, run `nix run .#todos-web` and open http://127.0.0.1:8080.\n"
)


def with_root_note(app):
    """Answers anyone who opens the backend's URL in a browser."""

    async def wrapped(scope, receive, send):
        if scope["type"] == "http" and scope["method"] == "GET" and scope["path"] == "/":
            headers = [(b"content-type", b"text/plain; charset=utf-8")]
            await send({"type": "http.response.start", "status": 200, "headers": headers})
            await send({"type": "http.response.body", "body": ROOT_NOTE})
            return
        await app(scope, receive, send)

    return wrapped


def with_cors(app):
    """Lets the web frontend, served from another origin, call the API."""

    async def wrapped(scope, receive, send):
        if scope["type"] != "http":
            return await app(scope, receive, send)
        if scope["method"] == "OPTIONS":
            await send({"type": "http.response.start", "status": 204, "headers": CORS_HEADERS})
            await send({"type": "http.response.body", "body": b""})
            return

        async def send_with_cors(message):
            if message["type"] == "http.response.start":
                message = {**message, "headers": [*message.get("headers", []), *CORS_HEADERS]}
            await send(message)

        await app(scope, receive, send_with_cors)

    return wrapped


app = with_cors(with_root_note(TodoServiceASGIApplication(TodoServer())))


def main() -> None:
    port = int(os.environ.get("PORT", "8082"))
    print(f"todos-python listening on http://127.0.0.1:{port}", flush=True)
    uvicorn.run(app, host="127.0.0.1", port=port, log_level="warning")


if __name__ == "__main__":
    main()
