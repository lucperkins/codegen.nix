$version: "2"

namespace acme.common

enum Priority {
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
}

/// A calendar date, such as 2027-01-15.
@pattern("^\\d{4}-\\d{2}-\\d{2}$")
string Date
