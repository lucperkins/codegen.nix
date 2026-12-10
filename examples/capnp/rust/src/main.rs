//! Reads a TodoList message from stdin, such as one the Go program writes, and
//! prints it.

// capnpc-rust refers to each schema file's code as `crate::<file>_capnp`, so
// the generated modules live at the crate root. This program doesn't use all of
// their items, such as the `sampleTodos` constant.
#[allow(dead_code)]
#[path = "gen/acme/common/common_capnp.rs"]
mod common_capnp;
#[allow(dead_code)]
#[path = "gen/acme/todo/todo_capnp.rs"]
mod todo_capnp;

use std::io::{self, BufReader, Write};

use common_capnp::Priority;

fn main() -> capnp::Result<()> {
    let message = capnp::serialize::read_message(
        BufReader::new(io::stdin().lock()),
        capnp::message::ReaderOptions::new(),
    )?;
    let list = message.get_root::<todo_capnp::todo_list::Reader>()?;

    let mut out = io::stdout().lock();
    let mut done = 0;
    let todos = list.get_todos()?;
    for todo in todos {
        if todo.get_completed() {
            done += 1;
        }
        let priority = match todo.get_priority()? {
            Priority::Low => "low",
            Priority::Medium => "medium",
            Priority::High => "high",
        };
        write!(
            out,
            "[{}] {}  {} ({priority})",
            if todo.get_completed() { "x" } else { " " },
            todo.get_id()?.to_str()?,
            todo.get_title()?.to_str()?,
        )?;
        if todo.has_due_date() {
            let date = todo.get_due_date()?;
            write!(
                out,
                ", due {:04}-{:02}-{:02}",
                date.get_year(),
                date.get_month(),
                date.get_day()
            )?;
        }
        writeln!(out)?;
    }
    writeln!(out, "{} todos, {done} done", todos.len())?;
    Ok(())
}
