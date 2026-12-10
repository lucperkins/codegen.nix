// Writes a TodoList FlatBuffer to stdout (`todos write`), or reads one from
// stdin and prints it (`todos read`), using the code codegen.nix generates
// into ./gen.
package main

import (
	"errors"
	"fmt"
	"io"
	"os"

	flatbuffers "github.com/google/flatbuffers/go"

	"example.com/todos/gen/acme"
	"example.com/todos/gen/acme/common"
)

type date struct {
	year       int16
	month, day byte
}

type item struct {
	id, title string
	completed bool
	priority  common.Priority
	createdAt int64
	dueDate   *date
}

// The same list as every other `write` in this example, so their buffers
// decode to the same JSON.
var items = []item{
	{"1", "Write the schema", true, common.PriorityHigh, 1765324800, &date{2026, 12, 1}},
	{"2", "Generate code for every language", true, common.PriorityMedium, 1765411200, nil},
	{"3", "Ship it", false, common.PriorityLow, 1765497600, &date{2026, 12, 24}},
}

func write() error {
	b := flatbuffers.NewBuilder(0)
	// Strings, vectors, and tables can't be built while another table is in
	// progress, so build each todo's strings first.
	todos := make([]flatbuffers.UOffsetT, len(items))
	for i, it := range items {
		id := b.CreateString(it.id)
		title := b.CreateString(it.title)
		acme.TodoStart(b)
		acme.TodoAddId(b, id)
		acme.TodoAddTitle(b, title)
		acme.TodoAddCompleted(b, it.completed)
		acme.TodoAddPriority(b, it.priority)
		acme.TodoAddCreatedAt(b, it.createdAt)
		if d := it.dueDate; d != nil {
			acme.TodoAddDueDate(b, common.CreateDate(b, d.year, d.month, d.day))
		}
		todos[i] = acme.TodoEnd(b)
	}
	// Vectors are built back to front.
	acme.TodoListStartTodosVector(b, len(todos))
	for i := len(todos) - 1; i >= 0; i-- {
		b.PrependUOffsetT(todos[i])
	}
	vec := b.EndVector(len(todos))
	acme.TodoListStart(b)
	acme.TodoListAddTodos(b, vec)
	acme.FinishTodoListBuffer(b, acme.TodoListEnd(b))
	_, err := os.Stdout.Write(b.FinishedBytes())
	return err
}

func read() error {
	buf, err := io.ReadAll(os.Stdin)
	if err != nil {
		return err
	}
	if !acme.TodoListBufferHasIdentifier(buf) {
		return errors.New(`stdin isn't a TodoList buffer (no "TODO" identifier)`)
	}
	list := acme.GetRootAsTodoList(buf, 0)
	fmt.Printf("%d todos\n", list.TodosLength())
	var todo acme.Todo
	var d common.Date
	for i := range list.TodosLength() {
		list.Todos(&todo, i)
		check := " "
		if todo.Completed() {
			check = "x"
		}
		due := ""
		if todo.DueDate(&d) != nil {
			due = fmt.Sprintf(", due %04d-%02d-%02d", d.Year(), d.Month(), d.Day())
		}
		fmt.Printf("[%s] %s %s (%s%s)\n", check, todo.Id(), todo.Title(), todo.Priority(), due)
	}
	return nil
}

func main() {
	var err error
	switch {
	case len(os.Args) == 2 && os.Args[1] == "write":
		err = write()
	case len(os.Args) == 2 && os.Args[1] == "read":
		err = read()
	default:
		err = errors.New("usage: todos write | todos read")
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "todos:", err)
		os.Exit(1)
	}
}
