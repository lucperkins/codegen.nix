@0xecd29252c358f6b2;

using Go = import "/go.capnp";

$Go.package("common");
$Go.import("example.com/todos/gen/acme/common");

# How urgent something is.
enum Priority {
  low @0;
  medium @1;
  high @2;
}

# A calendar date, with no time or time zone.
struct Date {
  year @0 :Int16;
  # 1 to 12.
  month @1 :UInt8;
  # 1 to 31.
  day @2 :UInt8;
}
