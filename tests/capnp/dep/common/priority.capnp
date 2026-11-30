@0xbd316e60cb771ed5;

using Go = import "/go.capnp";
using Java = import "/capnp/java.capnp";

$Go.package("common");
$Go.import("example.com/gen/go/common");
$Java.package("com.example.common");
$Java.outerClassname("PriorityProto");

enum Priority {
  low @0;
  high @1;
}
