// A TodoService backend in Go, using connect-go and the code codegen.nix generates
// into ./gen.
package main

import (
	"cmp"
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"log"
	"net/http"
	"os"
	"strings"
	"sync"

	"connectrpc.com/connect"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	todov1 "example.com/todos/gen/acme/todo/v1"
	"example.com/todos/gen/acme/todo/v1/todov1connect"
)

// todoServer keeps todos in memory, in creation order.
type todoServer struct {
	mu    sync.Mutex
	todos []*todov1.Todo
}

var _ todov1connect.TodoServiceHandler = (*todoServer)(nil)

func (s *todoServer) ListTodos(
	_ context.Context,
	_ *connect.Request[todov1.ListTodosRequest],
) (*connect.Response[todov1.ListTodosResponse], error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	todos := make([]*todov1.Todo, len(s.todos))
	for i, t := range s.todos {
		todos[i] = proto.Clone(t).(*todov1.Todo)
	}
	return connect.NewResponse(&todov1.ListTodosResponse{Todos: todos}), nil
}

func (s *todoServer) CreateTodo(
	_ context.Context,
	req *connect.Request[todov1.CreateTodoRequest],
) (*connect.Response[todov1.CreateTodoResponse], error) {
	title := strings.TrimSpace(req.Msg.GetTitle())
	if title == "" {
		return nil, connect.NewError(connect.CodeInvalidArgument, errors.New("title must not be empty"))
	}
	todo := &todov1.Todo{
		Id:        newID(),
		Title:     title,
		Priority:  req.Msg.GetPriority(),
		CreatedAt: timestamppb.Now(),
		DueDate:   req.Msg.GetDueDate(),
	}
	s.mu.Lock()
	s.todos = append(s.todos, todo)
	s.mu.Unlock()
	return connect.NewResponse(&todov1.CreateTodoResponse{Todo: proto.Clone(todo).(*todov1.Todo)}), nil
}

func (s *todoServer) UpdateTodo(
	_ context.Context,
	req *connect.Request[todov1.UpdateTodoRequest],
) (*connect.Response[todov1.UpdateTodoResponse], error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, t := range s.todos {
		if t.GetId() == req.Msg.GetId() {
			t.Completed = req.Msg.GetCompleted()
			return connect.NewResponse(&todov1.UpdateTodoResponse{Todo: proto.Clone(t).(*todov1.Todo)}), nil
		}
	}
	return nil, notFound(req.Msg.GetId())
}

func (s *todoServer) DeleteTodo(
	_ context.Context,
	req *connect.Request[todov1.DeleteTodoRequest],
) (*connect.Response[todov1.DeleteTodoResponse], error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i, t := range s.todos {
		if t.GetId() == req.Msg.GetId() {
			s.todos = append(s.todos[:i], s.todos[i+1:]...)
			return connect.NewResponse(&todov1.DeleteTodoResponse{}), nil
		}
	}
	return nil, notFound(req.Msg.GetId())
}

// rootNote answers anyone who opens the backend's URL in a browser.
const rootNote = "This is the Go TodoService backend. It serves a Connect API, not web pages. For the web frontend, run `nix run .#todos-web` and open http://127.0.0.1:8080.\n"

func notFound(id string) error {
	return connect.NewError(connect.CodeNotFound, errors.New("no todo with id "+id))
}

func newID() string {
	b := make([]byte, 8)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

// withCORS lets the web frontend, served from another origin, call the API.
func withCORS(h http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hdr := w.Header()
		hdr.Set("Access-Control-Allow-Origin", "*")
		hdr.Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		hdr.Set("Access-Control-Allow-Headers", "Content-Type, Connect-Protocol-Version, Connect-Timeout-Ms, X-User-Agent")
		hdr.Set("Access-Control-Expose-Headers", "Grpc-Status, Grpc-Message, Grpc-Status-Details-Bin")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		h.ServeHTTP(w, r)
	})
}

func main() {
	addr := "127.0.0.1:" + cmp.Or(os.Getenv("PORT"), "8081")
	mux := http.NewServeMux()
	mux.Handle(todov1connect.NewTodoServiceHandler(&todoServer{}))
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte(rootNote))
	})
	log.Printf("todos-go listening on http://%s", addr)
	log.Fatal(http.ListenAndServe(addr, withCORS(mux)))
}
