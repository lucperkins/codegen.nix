//! A Todo API client in Rust, using the reqwest-based crate that codegen.nix
//! generates into ../todo-client with openapi-generator.

use std::env;
use std::error::Error;

use chrono::NaiveDate;
use todo_client::apis::configuration::Configuration;
use todo_client::apis::todos_api::{self, DeleteTodoError};
use todo_client::apis::Error as ApiError;
use todo_client::models::{NewTodo, Priority, Todo, TodoUpdate};

fn describe(todo: &Todo) -> String {
    let due = todo
        .due_date
        .map(|d| format!(", due {d}"))
        .unwrap_or_default();
    let done = if todo.completed { "x" } else { " " };
    format!("[{done}] {} ({}{due})", todo.title, todo.priority)
}

fn main() -> Result<(), Box<dyn Error>> {
    let config = Configuration {
        base_path: env::var("TODOS_URL").unwrap_or_else(|_| "http://127.0.0.1:8080".into()),
        ..Configuration::default()
    };

    let created = todos_api::create_todo(
        &config,
        NewTodo {
            priority: Some(Priority::High),
            due_date: NaiveDate::from_ymd_opt(2027, 1, 15),
            ..NewTodo::new("Try the Rust client".into())
        },
    )?;
    println!("created {}", describe(&created));

    let updated = todos_api::update_todo(&config, &created.id, TodoUpdate::new(true))?;
    println!("updated {}", describe(&updated));

    let todos = todos_api::list_todos(&config)?;
    println!("listed {} todo(s)", todos.len());
    for todo in &todos {
        println!("  {}", describe(todo));
    }

    todos_api::delete_todo(&config, &created.id)?;
    println!("deleted {}", created.id);

    // The spec's 404 response is parsed into the generated Error model.
    match todos_api::delete_todo(&config, &created.id) {
        Err(ApiError::ResponseError(response)) => {
            let message = match response.entity {
                Some(DeleteTodoError::Status404(error)) => error.message,
                _ => response.content,
            };
            println!("deleting again: {} {message}", response.status.as_u16());
        }
        other => return Err(format!("expected a 404, got {other:?}").into()),
    }
    Ok(())
}
