$version: "2"

namespace acme.todo

use acme.common#Priority
use aws.protocols#restJson1
use smithy.framework#ValidationException

@restJson1
@title("Todo API")
service Todos {
    version: "2026-01-01"
    operations: [
        CreateTodo
        PurgeTodos
    ]
    errors: [
        ValidationException
    ]
}

@http(method: "POST", uri: "/todos", code: 201)
operation CreateTodo {
    input := {
        @required
        title: String

        priority: Priority
    }

    output := {
        @required
        id: Integer
    }
}

@tags(["internal"])
@http(method: "POST", uri: "/purge", code: 200)
operation PurgeTodos {
    input := {}
    output := {}
}
