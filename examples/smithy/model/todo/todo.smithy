$version: "2"

namespace acme.todo

use acme.common#Date
use acme.common#Priority
use aws.protocols#restJson1
use smithy.framework#ValidationException

/// Keeps a list of things to do.
@restJson1
@title("Todo API")
service Todos {
    version: "2026-12-01"
    resources: [
        Todo
    ]
    errors: [
        ValidationException
    ]
}

resource Todo {
    identifiers: {
        id: TodoId
    }
    create: CreateTodo
    update: UpdateTodo
    delete: DeleteTodo
    list: ListTodos
}

string TodoId

@length(min: 1, max: 200)
string Title

structure TodoItem {
    @required
    id: TodoId

    @required
    title: Title

    @required
    priority: Priority

    @required
    completed: Boolean

    @required
    createdAt: Timestamp

    dueDate: Date
}

list TodoItems {
    member: TodoItem
}

@readonly
@http(method: "GET", uri: "/todos", code: 200)
operation ListTodos {
    input := {}

    output := {
        @required
        todos: TodoItems
    }
}

@http(method: "POST", uri: "/todos", code: 201)
operation CreateTodo {
    input := {
        @required
        title: Title

        priority: Priority = "medium"

        dueDate: Date
    }

    output := {
        @required
        todo: TodoItem
    }
}

@http(method: "PATCH", uri: "/todos/{id}", code: 200)
operation UpdateTodo {
    input := {
        @required
        @httpLabel
        id: TodoId

        @required
        completed: Boolean
    }

    output := {
        @required
        todo: TodoItem
    }

    errors: [
        TodoNotFound
    ]
}

@idempotent
@http(method: "DELETE", uri: "/todos/{id}", code: 204)
operation DeleteTodo {
    input := {
        @required
        @httpLabel
        id: TodoId
    }

    output := {}

    errors: [
        TodoNotFound
    ]
}

@error("client")
@httpError(404)
structure TodoNotFound {
    @required
    message: String
}
