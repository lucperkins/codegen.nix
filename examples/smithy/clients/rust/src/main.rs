//! A Todo API client in Rust, using the crate that codegen.nix generates into
//! ../todo-client with smithy-rs.

use std::env;
use std::error::Error;

use aws_smithy_http_client::Builder;
use todo_client::operation::delete_todo::DeleteTodoError;
use todo_client::types::{Priority, TodoItem};
use todo_client::{Client, Config};

fn describe(todo: &TodoItem) -> String {
    let due = todo
        .due_date()
        .map(|d| format!(", due {d}"))
        .unwrap_or_default();
    let done = if todo.completed() { "x" } else { " " };
    format!("[{done}] {} ({}{due})", todo.title(), todo.priority())
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn Error>> {
    let url = env::var("TODOS_URL").unwrap_or_else(|_| "http://127.0.0.1:8080".into());
    let client = Client::from_conf(
        Config::builder()
            .endpoint_url(url)
            .http_client(Builder::new().build_http())
            .build(),
    );

    let created = client
        .create_todo()
        .title("Try the Rust client")
        .priority(Priority::High)
        .due_date("2027-01-15")
        .send()
        .await?;
    let todo = created.todo();
    println!("created {}", describe(todo));

    let updated = client
        .update_todo()
        .id(todo.id())
        .completed(true)
        .send()
        .await?;
    println!("updated {}", describe(updated.todo()));

    let listed = client.list_todos().send().await?;
    println!("listed {} todo(s)", listed.todos().len());
    for todo in listed.todos() {
        println!("  {}", describe(todo));
    }

    client.delete_todo().id(todo.id()).send().await?;
    println!("deleted {}", todo.id());

    // The model's error is a typed variant.
    match client.delete_todo().id(todo.id()).send().await {
        Err(error) => match error.into_service_error() {
            DeleteTodoError::TodoNotFound(error) => {
                println!("deleting again: 404 {}", error.message());
            }
            error => return Err(error.into()),
        },
        Ok(_) => return Err("expected a 404".into()),
    }

    // So is a failed constraint, which the server checks before any handler.
    match client.create_todo().title("").send().await {
        Err(error) => println!("empty title: {}", error.into_service_error()),
        Ok(_) => return Err("expected a validation error".into()),
    }
    Ok(())
}
