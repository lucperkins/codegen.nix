@0xb6c5fd86a66caa4a;

using Go = import "/go.capnp";
using Java = import "/capnp/java.capnp";
using Common = import "/common/priority.capnp";

$Go.package("acme");
$Go.import("example.com/gen/go/acme");
$Java.package("com.example.acme");
$Java.outerClassname("TodoProto");

struct Todo {
  title @0 :Text;
  priority @1 :Common.Priority;
}

const defaultTodo :Todo = (title = "Write tests", priority = high);
