// The Todo API server, built on the code codegen.nix generates into ./api with
// oapi-codegen. It implements api.StrictServerInterface, so each handler takes
// and returns typed values, and the generated code handles routing, path
// parameters, and JSON.
package main

import (
	"cmp"
	"context"
	"crypto/rand"
	"encoding/hex"
	"log"
	"net"
	"net/http"
	"os"
	"slices"
	"strings"
	"sync"
	"time"

	"example.com/todos-server/api"
)

// todoServer keeps todos in memory, in creation order.
type todoServer struct {
	mu    sync.Mutex
	todos []api.Todo
}

var _ api.StrictServerInterface = (*todoServer)(nil)

func (s *todoServer) ListTodos(
	_ context.Context,
	_ api.ListTodosRequestObject,
) (api.ListTodosResponseObject, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return api.ListTodos200JSONResponse(slices.Clone(s.todos)), nil
}

func (s *todoServer) CreateTodo(
	_ context.Context,
	req api.CreateTodoRequestObject,
) (api.CreateTodoResponseObject, error) {
	title := strings.TrimSpace(req.Body.Title)
	if title == "" {
		return api.CreateTodo400JSONResponse{Message: "title must not be empty"}, nil
	}
	priority := cmp.Or(deref(req.Body.Priority), api.Medium)
	if !priority.Valid() {
		return api.CreateTodo400JSONResponse{Message: "unknown priority " + string(priority)}, nil
	}
	todo := api.Todo{
		Id:        newID(),
		Title:     title,
		Priority:  priority,
		CreatedAt: time.Now().UTC(),
		DueDate:   req.Body.DueDate,
	}
	s.mu.Lock()
	s.todos = append(s.todos, todo)
	s.mu.Unlock()
	return api.CreateTodo201JSONResponse(todo), nil
}

func (s *todoServer) UpdateTodo(
	_ context.Context,
	req api.UpdateTodoRequestObject,
) (api.UpdateTodoResponseObject, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i := range s.todos {
		if s.todos[i].Id == req.Id {
			s.todos[i].Completed = req.Body.Completed
			return api.UpdateTodo200JSONResponse(s.todos[i]), nil
		}
	}
	return api.UpdateTodo404JSONResponse(notFound(req.Id)), nil
}

func (s *todoServer) DeleteTodo(
	_ context.Context,
	req api.DeleteTodoRequestObject,
) (api.DeleteTodoResponseObject, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i := range s.todos {
		if s.todos[i].Id == req.Id {
			s.todos = slices.Delete(s.todos, i, i+1)
			return api.DeleteTodo204Response{}, nil
		}
	}
	return api.DeleteTodo404JSONResponse(notFound(req.Id)), nil
}

func notFound(id string) api.Error {
	return api.Error{Message: "no todo with id " + id}
}

func deref[T any](p *T) T {
	if p == nil {
		var zero T
		return zero
	}
	return *p
}

func newID() string {
	b := make([]byte, 8)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func main() {
	// PORT=0 picks a free port; the log line says which.
	ln, err := net.Listen("tcp", "127.0.0.1:"+cmp.Or(os.Getenv("PORT"), "8080"))
	if err != nil {
		log.Fatal(err)
	}
	handler := api.Handler(api.NewStrictHandler(&todoServer{}, nil))
	log.Printf("todos-server listening on http://%s", ln.Addr())
	log.Fatal(http.Serve(ln, handler))
}
