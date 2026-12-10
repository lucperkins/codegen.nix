//! Writes a TodoList FlatBuffer to stdout (`todos write`), or reads one from
//! stdin and prints it (`todos read`), using the code codegen.nix generates
//! into ./gen.

use std::io::{self, Read, Write};
use std::process::ExitCode;

#[path = "gen/mod.rs"]
#[allow(clippy::all, unused_imports, dead_code, non_snake_case)]
mod fb;

use fb::acme::common::{Date, Priority};
use fb::acme::{Todo, TodoArgs, TodoList, TodoListArgs};

struct Item {
    id: &'static str,
    title: &'static str,
    completed: bool,
    priority: Priority,
    created_at: i64,
    due_date: Option<Date>,
}

// The same list as every other `write` in this example, so their buffers
// decode to the same JSON.
fn items() -> Vec<Item> {
    vec![
        Item {
            id: "1",
            title: "Write the schema",
            completed: true,
            priority: Priority::High,
            created_at: 1_765_324_800,
            due_date: Some(Date::new(2026, 12, 1)),
        },
        Item {
            id: "2",
            title: "Generate code for every language",
            completed: true,
            priority: Priority::Medium,
            created_at: 1_765_411_200,
            due_date: None,
        },
        Item {
            id: "3",
            title: "Ship it",
            completed: false,
            priority: Priority::Low,
            created_at: 1_765_497_600,
            due_date: Some(Date::new(2026, 12, 24)),
        },
    ]
}

fn write() -> io::Result<()> {
    let mut builder = flatbuffers::FlatBufferBuilder::new();
    let todos: Vec<_> = items()
        .iter()
        .map(|item| {
            let id = builder.create_string(item.id);
            let title = builder.create_string(item.title);
            Todo::create(
                &mut builder,
                &TodoArgs {
                    id: Some(id),
                    title: Some(title),
                    completed: item.completed,
                    priority: item.priority,
                    created_at: item.created_at,
                    due_date: item.due_date.as_ref(),
                },
            )
        })
        .collect();
    let todos = builder.create_vector(&todos);
    let list = TodoList::create(&mut builder, &TodoListArgs { todos: Some(todos) });
    fb::acme::finish_todo_list_buffer(&mut builder, list);
    io::stdout().write_all(builder.finished_data())
}

fn read() -> Result<(), String> {
    let mut buf = Vec::new();
    io::stdin()
        .read_to_end(&mut buf)
        .map_err(|e| e.to_string())?;
    if !fb::acme::todo_list_buffer_has_identifier(&buf) {
        return Err("stdin isn't a TodoList buffer (no \"TODO\" identifier)".into());
    }
    // Verifies the buffer before reading it.
    let list = fb::acme::root_as_todo_list(&buf).map_err(|e| e.to_string())?;
    let todos = list.todos().unwrap_or_default();
    println!("{} todos", todos.len());
    for todo in todos {
        let check = if todo.completed() { "x" } else { " " };
        let priority = todo.priority();
        let priority = priority
            .variant_name()
            .map_or_else(|| format!("Priority({})", priority.0), String::from);
        let due = todo
            .due_date()
            .map(|d| format!(", due {:04}-{:02}-{:02}", d.year(), d.month(), d.day()))
            .unwrap_or_default();
        println!(
            "[{check}] {} {} ({priority}{due})",
            todo.id().unwrap_or(""),
            todo.title().unwrap_or("")
        );
    }
    Ok(())
}

fn main() -> ExitCode {
    let result = match std::env::args().nth(1).as_deref() {
        Some("write") => write().map_err(|e| e.to_string()),
        Some("read") => read(),
        _ => Err("usage: todos write | todos read".into()),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("todos: {e}");
            ExitCode::FAILURE
        }
    }
}
