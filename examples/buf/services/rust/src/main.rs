//! A TodoService backend in Rust, using connect-rust and the code codegen.nix
//! generates into ./gen.

#[path = "gen/connect/mod.rs"]
pub mod connect;
#[path = "gen/buffa/mod.rs"]
pub mod proto;

use std::sync::{Arc, Mutex};

use axum::http::{HeaderName, Method};
use buffa_types::google::protobuf::Timestamp;
use connect::acme::todo::v1::TodoService;
use connectrpc::{ConnectError, RequestContext, Response, Router, ServiceRequest, ServiceResult};
use proto::acme::todo::v1::{
    CreateTodoRequest, CreateTodoResponse, DeleteTodoRequest, DeleteTodoResponse, ListTodosRequest,
    ListTodosResponse, Todo, UpdateTodoRequest, UpdateTodoResponse,
};
use proto::google::r#type::Date;
use tower_http::cors::{Any, CorsLayer};

/// Keeps todos in memory, in creation order.
#[derive(Default)]
struct TodoServer {
    todos: Mutex<Vec<Todo>>,
}

const ROOT_NOTE: &str = "This is the Rust TodoService backend. It serves a Connect API, not web pages. For the web frontend, run `nix run .#todos-web` and open http://127.0.0.1:8080.\n";

fn not_found(id: &str) -> ConnectError {
    ConnectError::not_found(format!("no todo with id {id}"))
}

// Returning concrete messages refines the trait's `impl Encodable` return type.
#[allow(refining_impl_trait)]
impl TodoService for TodoServer {
    async fn list_todos(
        &self,
        _ctx: RequestContext,
        _request: ServiceRequest<'_, ListTodosRequest>,
    ) -> ServiceResult<ListTodosResponse> {
        let todos = self.todos.lock().unwrap().clone();
        Response::ok(ListTodosResponse {
            todos,
            ..Default::default()
        })
    }

    async fn create_todo(
        &self,
        _ctx: RequestContext,
        request: ServiceRequest<'_, CreateTodoRequest>,
    ) -> ServiceResult<CreateTodoResponse> {
        let title = request.title.trim();
        if title.is_empty() {
            return Err(ConnectError::invalid_argument("title must not be empty"));
        }
        let todo = Todo {
            id: format!("{:016x}", rand::random::<u64>()),
            title: title.to_string(),
            priority: request.priority,
            created_at: Timestamp::now().into(),
            due_date: match request.due_date.as_option() {
                Some(date) => Date {
                    year: date.year,
                    month: date.month,
                    day: date.day,
                    ..Default::default()
                }
                .into(),
                None => Default::default(),
            },
            ..Default::default()
        };
        self.todos.lock().unwrap().push(todo.clone());
        Response::ok(CreateTodoResponse {
            todo: todo.into(),
            ..Default::default()
        })
    }

    async fn update_todo(
        &self,
        _ctx: RequestContext,
        request: ServiceRequest<'_, UpdateTodoRequest>,
    ) -> ServiceResult<UpdateTodoResponse> {
        let mut todos = self.todos.lock().unwrap();
        let todo = todos
            .iter_mut()
            .find(|t| t.id == request.id)
            .ok_or_else(|| not_found(request.id))?;
        todo.completed = request.completed;
        Response::ok(UpdateTodoResponse {
            todo: todo.clone().into(),
            ..Default::default()
        })
    }

    async fn delete_todo(
        &self,
        _ctx: RequestContext,
        request: ServiceRequest<'_, DeleteTodoRequest>,
    ) -> ServiceResult<DeleteTodoResponse> {
        let mut todos = self.todos.lock().unwrap();
        let index = todos
            .iter()
            .position(|t| t.id == request.id)
            .ok_or_else(|| not_found(request.id))?;
        todos.remove(index);
        Response::ok(DeleteTodoResponse::default())
    }
}

#[tokio::main]
async fn main() {
    let connect = Router::new().add_service(Arc::new(TodoServer::default()));

    // Lets the web frontend, served from another origin, call the API.
    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods([Method::GET, Method::POST, Method::OPTIONS])
        .allow_headers([
            HeaderName::from_static("content-type"),
            HeaderName::from_static("connect-protocol-version"),
            HeaderName::from_static("connect-timeout-ms"),
            HeaderName::from_static("x-user-agent"),
        ])
        .expose_headers([
            HeaderName::from_static("grpc-status"),
            HeaderName::from_static("grpc-message"),
            HeaderName::from_static("grpc-status-details-bin"),
        ]);

    // Answers anyone who opens the backend's URL in a browser.
    let root_note = || async { ROOT_NOTE };
    let app = axum::Router::new()
        .route("/", axum::routing::get(root_note))
        .fallback_service(connect.into_axum_service())
        .layer(cors);

    let port = std::env::var("PORT").unwrap_or_else(|_| "8083".to_string());
    let addr = format!("127.0.0.1:{port}");
    let listener = tokio::net::TcpListener::bind(&addr).await.unwrap();
    println!("todos-rust listening on http://{addr}");
    axum::serve(listener, app).await.unwrap();
}
