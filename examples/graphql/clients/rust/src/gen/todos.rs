#![allow(clippy::all, warnings)]
pub struct ListTodos;
pub mod list_todos {
    #![allow(dead_code)]
    use std::result::Result;
    pub const OPERATION_NAME: &str = "ListTodos";
    pub const QUERY : & str = "fragment TodoFields on Todo {\n  id\n  title\n  completed\n  priority\n  dueDate\n}\n\nquery ListTodos($completed: Boolean) {\n  todos(completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation CreateTodo($input: CreateTodoInput!) {\n  createTodo(input: $input) {\n    ...TodoFields\n  }\n}\n\nmutation UpdateTodo($id: ID!, $completed: Boolean!) {\n  updateTodo(id: $id, completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation DeleteTodo($id: ID!) {\n  deleteTodo(id: $id)\n}\n" ;
    use super::*;
    use serde::{Deserialize, Serialize};
    #[allow(dead_code)]
    type Boolean = bool;
    #[allow(dead_code)]
    type Float = f64;
    #[allow(dead_code)]
    type Int = i64;
    #[allow(dead_code)]
    type ID = String;
    type Date = crate::scalars::Date;
    #[derive(Debug)]
    pub enum Priority {
        LOW,
        MEDIUM,
        HIGH,
        Other(String),
    }
    impl ::serde::Serialize for Priority {
        fn serialize<S: ::serde::Serializer>(&self, ser: S) -> Result<S::Ok, S::Error> {
            ser.serialize_str(match *self {
                Priority::LOW => "LOW",
                Priority::MEDIUM => "MEDIUM",
                Priority::HIGH => "HIGH",
                Priority::Other(ref s) => &s,
            })
        }
    }
    impl<'de> ::serde::Deserialize<'de> for Priority {
        fn deserialize<D: ::serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
            let s: String = ::serde::Deserialize::deserialize(deserializer)?;
            match s.as_str() {
                "LOW" => Ok(Priority::LOW),
                "MEDIUM" => Ok(Priority::MEDIUM),
                "HIGH" => Ok(Priority::HIGH),
                _ => Ok(Priority::Other(s)),
            }
        }
    }
    #[derive(Serialize)]
    #[serde(crate = ":: serde")]
    pub struct Variables {
        pub completed: Option<Boolean>,
    }
    impl Variables {}
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct TodoFields {
        pub id: ID,
        pub title: String,
        pub completed: Boolean,
        pub priority: Priority,
        #[serde(rename = "dueDate")]
        pub due_date: Option<Date>,
    }
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct ResponseData {
        pub todos: Vec<ListTodosTodos>,
    }
    pub type ListTodosTodos = TodoFields;
}
impl graphql_client::GraphQLQuery for ListTodos {
    type Variables = list_todos::Variables;
    type ResponseData = list_todos::ResponseData;
    fn build_query(variables: Self::Variables) -> graphql_client::QueryBody<Self::Variables> {
        graphql_client::QueryBody {
            variables,
            query: list_todos::QUERY,
            operation_name: list_todos::OPERATION_NAME,
        }
    }
}
pub struct CreateTodo;
pub mod create_todo {
    #![allow(dead_code)]
    use std::result::Result;
    pub const OPERATION_NAME: &str = "CreateTodo";
    pub const QUERY : & str = "fragment TodoFields on Todo {\n  id\n  title\n  completed\n  priority\n  dueDate\n}\n\nquery ListTodos($completed: Boolean) {\n  todos(completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation CreateTodo($input: CreateTodoInput!) {\n  createTodo(input: $input) {\n    ...TodoFields\n  }\n}\n\nmutation UpdateTodo($id: ID!, $completed: Boolean!) {\n  updateTodo(id: $id, completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation DeleteTodo($id: ID!) {\n  deleteTodo(id: $id)\n}\n" ;
    use super::*;
    use serde::{Deserialize, Serialize};
    #[allow(dead_code)]
    type Boolean = bool;
    #[allow(dead_code)]
    type Float = f64;
    #[allow(dead_code)]
    type Int = i64;
    #[allow(dead_code)]
    type ID = String;
    type Date = crate::scalars::Date;
    #[derive(Debug)]
    pub enum Priority {
        LOW,
        MEDIUM,
        HIGH,
        Other(String),
    }
    impl ::serde::Serialize for Priority {
        fn serialize<S: ::serde::Serializer>(&self, ser: S) -> Result<S::Ok, S::Error> {
            ser.serialize_str(match *self {
                Priority::LOW => "LOW",
                Priority::MEDIUM => "MEDIUM",
                Priority::HIGH => "HIGH",
                Priority::Other(ref s) => &s,
            })
        }
    }
    impl<'de> ::serde::Deserialize<'de> for Priority {
        fn deserialize<D: ::serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
            let s: String = ::serde::Deserialize::deserialize(deserializer)?;
            match s.as_str() {
                "LOW" => Ok(Priority::LOW),
                "MEDIUM" => Ok(Priority::MEDIUM),
                "HIGH" => Ok(Priority::HIGH),
                _ => Ok(Priority::Other(s)),
            }
        }
    }
    #[derive(Serialize)]
    #[serde(crate = ":: serde")]
    pub struct CreateTodoInput {
        pub title: String,
        pub priority: Option<Priority>,
        #[serde(rename = "dueDate")]
        pub due_date: Option<Date>,
    }
    #[derive(Serialize)]
    #[serde(crate = ":: serde")]
    pub struct Variables {
        pub input: CreateTodoInput,
    }
    impl Variables {}
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct TodoFields {
        pub id: ID,
        pub title: String,
        pub completed: Boolean,
        pub priority: Priority,
        #[serde(rename = "dueDate")]
        pub due_date: Option<Date>,
    }
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct ResponseData {
        #[serde(rename = "createTodo")]
        pub create_todo: CreateTodoCreateTodo,
    }
    pub type CreateTodoCreateTodo = TodoFields;
}
impl graphql_client::GraphQLQuery for CreateTodo {
    type Variables = create_todo::Variables;
    type ResponseData = create_todo::ResponseData;
    fn build_query(variables: Self::Variables) -> graphql_client::QueryBody<Self::Variables> {
        graphql_client::QueryBody {
            variables,
            query: create_todo::QUERY,
            operation_name: create_todo::OPERATION_NAME,
        }
    }
}
pub struct UpdateTodo;
pub mod update_todo {
    #![allow(dead_code)]
    use std::result::Result;
    pub const OPERATION_NAME: &str = "UpdateTodo";
    pub const QUERY : & str = "fragment TodoFields on Todo {\n  id\n  title\n  completed\n  priority\n  dueDate\n}\n\nquery ListTodos($completed: Boolean) {\n  todos(completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation CreateTodo($input: CreateTodoInput!) {\n  createTodo(input: $input) {\n    ...TodoFields\n  }\n}\n\nmutation UpdateTodo($id: ID!, $completed: Boolean!) {\n  updateTodo(id: $id, completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation DeleteTodo($id: ID!) {\n  deleteTodo(id: $id)\n}\n" ;
    use super::*;
    use serde::{Deserialize, Serialize};
    #[allow(dead_code)]
    type Boolean = bool;
    #[allow(dead_code)]
    type Float = f64;
    #[allow(dead_code)]
    type Int = i64;
    #[allow(dead_code)]
    type ID = String;
    type Date = crate::scalars::Date;
    #[derive(Debug)]
    pub enum Priority {
        LOW,
        MEDIUM,
        HIGH,
        Other(String),
    }
    impl ::serde::Serialize for Priority {
        fn serialize<S: ::serde::Serializer>(&self, ser: S) -> Result<S::Ok, S::Error> {
            ser.serialize_str(match *self {
                Priority::LOW => "LOW",
                Priority::MEDIUM => "MEDIUM",
                Priority::HIGH => "HIGH",
                Priority::Other(ref s) => &s,
            })
        }
    }
    impl<'de> ::serde::Deserialize<'de> for Priority {
        fn deserialize<D: ::serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
            let s: String = ::serde::Deserialize::deserialize(deserializer)?;
            match s.as_str() {
                "LOW" => Ok(Priority::LOW),
                "MEDIUM" => Ok(Priority::MEDIUM),
                "HIGH" => Ok(Priority::HIGH),
                _ => Ok(Priority::Other(s)),
            }
        }
    }
    #[derive(Serialize)]
    #[serde(crate = ":: serde")]
    pub struct Variables {
        pub id: ID,
        pub completed: Boolean,
    }
    impl Variables {}
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct TodoFields {
        pub id: ID,
        pub title: String,
        pub completed: Boolean,
        pub priority: Priority,
        #[serde(rename = "dueDate")]
        pub due_date: Option<Date>,
    }
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct ResponseData {
        #[serde(rename = "updateTodo")]
        pub update_todo: UpdateTodoUpdateTodo,
    }
    pub type UpdateTodoUpdateTodo = TodoFields;
}
impl graphql_client::GraphQLQuery for UpdateTodo {
    type Variables = update_todo::Variables;
    type ResponseData = update_todo::ResponseData;
    fn build_query(variables: Self::Variables) -> graphql_client::QueryBody<Self::Variables> {
        graphql_client::QueryBody {
            variables,
            query: update_todo::QUERY,
            operation_name: update_todo::OPERATION_NAME,
        }
    }
}
pub struct DeleteTodo;
pub mod delete_todo {
    #![allow(dead_code)]
    use std::result::Result;
    pub const OPERATION_NAME: &str = "DeleteTodo";
    pub const QUERY : & str = "fragment TodoFields on Todo {\n  id\n  title\n  completed\n  priority\n  dueDate\n}\n\nquery ListTodos($completed: Boolean) {\n  todos(completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation CreateTodo($input: CreateTodoInput!) {\n  createTodo(input: $input) {\n    ...TodoFields\n  }\n}\n\nmutation UpdateTodo($id: ID!, $completed: Boolean!) {\n  updateTodo(id: $id, completed: $completed) {\n    ...TodoFields\n  }\n}\n\nmutation DeleteTodo($id: ID!) {\n  deleteTodo(id: $id)\n}\n" ;
    use super::*;
    use serde::{Deserialize, Serialize};
    #[allow(dead_code)]
    type Boolean = bool;
    #[allow(dead_code)]
    type Float = f64;
    #[allow(dead_code)]
    type Int = i64;
    #[allow(dead_code)]
    type ID = String;
    #[derive(Serialize)]
    #[serde(crate = ":: serde")]
    pub struct Variables {
        pub id: ID,
    }
    impl Variables {}
    #[derive(Deserialize, Debug)]
    #[serde(crate = ":: serde")]
    pub struct ResponseData {
        #[serde(rename = "deleteTodo")]
        pub delete_todo: Boolean,
    }
}
impl graphql_client::GraphQLQuery for DeleteTodo {
    type Variables = delete_todo::Variables;
    type ResponseData = delete_todo::ResponseData;
    fn build_query(variables: Self::Variables) -> graphql_client::QueryBody<Self::Variables> {
        graphql_client::QueryBody {
            variables,
            query: delete_todo::QUERY,
            operation_name: delete_todo::OPERATION_NAME,
        }
    }
}
