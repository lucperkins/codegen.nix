//! The Todo API server, built on the crate that codegen.nix generates into
//! ../todo-server-sdk with smithy-rs. Each handler takes and returns typed
//! values, and the generated code handles routing, JSON, and validating input
//! against the model's constraints.

use std::env;
use std::error::Error;
use std::sync::{Arc, Mutex};
use std::time::SystemTime;

use todo_server_sdk::error::{
    CreateTodoError, DeleteTodoError, ListTodosError, TodoNotFound, UpdateTodoError,
};
use todo_server_sdk::input::{CreateTodoInput, DeleteTodoInput, ListTodosInput, UpdateTodoInput};
use todo_server_sdk::model::TodoItem;
use todo_server_sdk::output::{
    CreateTodoOutput, DeleteTodoOutput, ListTodosOutput, UpdateTodoOutput,
};
use todo_server_sdk::server::{AddExtensionLayer, Extension};
use todo_server_sdk::{Todos, TodosConfig, serve};
use tokio::net::TcpListener;
use uuid::Uuid;

/// Todos in memory, in creation order.
type Store = Arc<Mutex<Vec<TodoItem>>>;

fn not_found(id: &str) -> TodoNotFound {
    TodoNotFound {
        message: format!("no todo with id {id}"),
    }
}

async fn list_todos(
    _: ListTodosInput,
    Extension(store): Extension<Store>,
) -> Result<ListTodosOutput, ListTodosError> {
    Ok(ListTodosOutput {
        todos: store.lock().unwrap().clone(),
    })
}

async fn create_todo(
    input: CreateTodoInput,
    Extension(store): Extension<Store>,
) -> Result<CreateTodoOutput, CreateTodoError> {
    let todo = TodoItem {
        id: Uuid::new_v4().to_string(),
        title: input.title,
        priority: input.priority,
        completed: false,
        created_at: SystemTime::now().into(),
        due_date: input.due_date,
    };
    store.lock().unwrap().push(todo.clone());
    Ok(CreateTodoOutput { todo })
}

async fn update_todo(
    input: UpdateTodoInput,
    Extension(store): Extension<Store>,
) -> Result<UpdateTodoOutput, UpdateTodoError> {
    let mut todos = store.lock().unwrap();
    let todo = todos
        .iter_mut()
        .find(|todo| todo.id == input.id)
        .ok_or_else(|| not_found(&input.id))?;
    todo.completed = input.completed;
    Ok(UpdateTodoOutput { todo: todo.clone() })
}

async fn delete_todo(
    input: DeleteTodoInput,
    Extension(store): Extension<Store>,
) -> Result<DeleteTodoOutput, DeleteTodoError> {
    let mut todos = store.lock().unwrap();
    let index = todos
        .iter()
        .position(|todo| todo.id == input.id)
        .ok_or_else(|| not_found(&input.id))?;
    todos.remove(index);
    Ok(DeleteTodoOutput {})
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn Error>> {
    let config = TodosConfig::builder()
        .layer(AddExtensionLayer::new(Store::default()))
        .build();
    // `build` fails if an operation in the model has no handler.
    let app = Todos::builder(config)
        .list_todos(list_todos)
        .create_todo(create_todo)
        .update_todo(update_todo)
        .delete_todo(delete_todo)
        .build()?;

    // PORT=0 picks a free port; the log line says which.
    let port: u16 = env::var("PORT").map_or(Ok(8080), |port| port.parse())?;
    let listener = TcpListener::bind(("127.0.0.1", port)).await?;
    eprintln!(
        "todos-server listening on http://{}",
        listener.local_addr()?
    );
    serve(listener, app.into_make_service()).await?;
    Ok(())
}
