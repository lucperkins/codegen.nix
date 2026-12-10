@0xca6650b2206aaf7b;

using Go = import "/go.capnp";
using Common = import "/acme/common/common.capnp";

$Go.package("todo");
$Go.import("example.com/todos/gen/acme/todo");

struct Todo {
  id @0 :Text;
  title @1 :Text;
  completed @2 :Bool;
  priority @3 :Common.Priority;
  # When the todo is due, if it has a due date.
  dueDate @4 :Common.Date;
}

# A list of todos, as one message. The Go program writes one, and the Rust
# program reads one.
struct TodoList {
  todos @0 :List(Todo);
}

# Todos for demos and tests, checked against the types above. The Go program
# writes them when it gets no arguments, and `nix build .#sample` evaluates
# them into a binary message (`capnp eval -obinary`).
const sampleTodos :TodoList = (
  todos = [
    (id = "1", title = "Write the schema", completed = true, priority = high),
    (id = "2", title = "Generate Go and Rust", completed = true, priority = medium),
    (id = "3", title = "Ship it", priority = low, dueDate = (year = 2027, month = 1, day = 15)),
  ]
);
