// A client for the todo API in Go, using the functions genqlient generates
// into ./api. It adds a todo, completes it, lists completed todos, and
// deletes it again.
package main

import (
	"cmp"
	"context"
	"fmt"
	"log"
	"net/http"
	"os"

	"github.com/Khan/genqlient/graphql"

	"example.com/todos/api"
)

func main() {
	url := cmp.Or(os.Getenv("TODOS_URL"), "http://127.0.0.1:4000/graphql")
	ctx := context.Background()
	client := graphql.NewClient(url, http.DefaultClient)

	priority := api.PriorityHigh
	dueDate := "2027-01-15"
	created, err := api.CreateTodo(ctx, client, api.CreateTodoInput{
		Title:    "Write the Go client",
		Priority: &priority,
		DueDate:  &dueDate,
	})
	if err != nil {
		log.Fatalf("createTodo: %v", err)
	}
	id := created.CreateTodo.Id
	fmt.Printf("created %s\n", created.CreateTodo.Title)

	if _, err := api.UpdateTodo(ctx, client, id, true); err != nil {
		log.Fatalf("updateTodo: %v", err)
	}

	completed := true
	list, err := api.ListTodos(ctx, client, &completed)
	if err != nil {
		log.Fatalf("todos: %v", err)
	}
	for _, todo := range list.Todos {
		printTodo(todo.TodoFields)
	}

	deleted, err := api.DeleteTodo(ctx, client, id)
	if err != nil {
		log.Fatalf("deleteTodo: %v", err)
	}
	fmt.Printf("deleted: %t\n", deleted.DeleteTodo)
}

func printTodo(todo api.TodoFields) {
	check := " "
	if todo.Completed {
		check = "x"
	}
	due := ""
	if todo.DueDate != nil {
		due = ", due " + *todo.DueDate
	}
	fmt.Printf("[%s] %s (%s%s)\n", check, todo.Title, todo.Priority, due)
}
