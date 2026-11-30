@0xd9297670e9118203;

using Go = import "/go.capnp";
using Java = import "/capnp/java.capnp";
# An absolute import of a file in the same module.
using Todo = import "/acme/todo.capnp";

$Go.package("acme");
$Go.import("example.com/gen/go/acme");
$Java.package("com.example.acme");
$Java.outerClassname("ListProto");

struct TodoList {
  items @0 :List(Todo.Todo);
}
