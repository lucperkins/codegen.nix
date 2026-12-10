//! A client for the todo API in Rust, using the types graphql-client
//! generates into ./gen. It adds a todo, completes it, lists completed todos,
//! and deletes it again.

use std::env;
use std::error::Error;

use graphql_client::{GraphQLQuery, Response};
use serde::de::DeserializeOwned;

// One module per operations file.
#[path = "gen/todos.rs"]
mod todos;

use todos::{
    CreateTodo, DeleteTodo, ListTodos, UpdateTodo, create_todo, delete_todo, list_todos,
    update_todo,
};

/// Rust types for the schema's custom scalars (see `--custom-scalars-module`
/// in flake.nix).
mod scalars {
    /// A calendar date, such as 2027-01-15.
    pub type Date = String;
}

type Result<T> = std::result::Result<T, Box<dyn Error>>;

/// Runs an operation and returns its data, or its errors as an error.
fn run<Q: GraphQLQuery>(url: &str, variables: Q::Variables) -> Result<Q::ResponseData>
where
    Q::ResponseData: DeserializeOwned,
{
    let response: Response<Q::ResponseData> = ureq::post(url)
        .send_json(Q::build_query(variables))?
        .body_mut()
        .read_json()?;
    if let Some(errors) = response.errors.filter(|e| !e.is_empty()) {
        let messages: Vec<String> = errors.iter().map(ToString::to_string).collect();
        return Err(messages.join("; ").into());
    }
    response.data.ok_or_else(|| "response has no data".into())
}

fn main() -> Result<()> {
    let url = env::var("TODOS_URL").unwrap_or_else(|_| "http://127.0.0.1:4000/graphql".into());

    let created = run::<CreateTodo>(
        &url,
        create_todo::Variables {
            input: create_todo::CreateTodoInput {
                title: "Write the Rust client".into(),
                priority: Some(create_todo::Priority::HIGH),
                due_date: Some("2027-01-15".into()),
            },
        },
    )?
    .create_todo;
    println!("created {}", created.title);

    run::<UpdateTodo>(
        &url,
        update_todo::Variables {
            id: created.id.clone(),
            completed: true,
        },
    )?;

    let list = run::<ListTodos>(
        &url,
        list_todos::Variables {
            completed: Some(true),
        },
    )?;
    for todo in list.todos {
        let check = if todo.completed { "x" } else { " " };
        let due = todo
            .due_date
            .map(|d| format!(", due {d}"))
            .unwrap_or_default();
        println!("[{check}] {} ({:?}{due})", todo.title, todo.priority);
    }

    let deleted = run::<DeleteTodo>(&url, delete_todo::Variables { id: created.id })?.delete_todo;
    println!("deleted: {deleted}");
    Ok(())
}
