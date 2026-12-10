// Writes a TodoList message to stdout, for the Rust program (or anything else
// that speaks Cap'n Proto) to read.
//
// Each argument is a todo's title, optionally prefixed with its priority, e.g.
// "high:Fix the build". With no arguments, it writes the sample list from the
// schema (`sampleTodos`).
package main

import (
	"fmt"
	"os"
	"strconv"
	"strings"

	capnp "capnproto.org/go/capnp/v3"

	"example.com/todos/gen/acme/common"
	"example.com/todos/gen/acme/todo"
)

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "todos-write:", err)
		os.Exit(1)
	}
}

func run(args []string) error {
	msg := todo.SampleTodos.Message()
	if len(args) > 0 {
		var err error
		if msg, err = build(args); err != nil {
			return err
		}
	}
	return capnp.NewEncoder(os.Stdout).Encode(msg)
}

func build(args []string) (*capnp.Message, error) {
	msg, seg, err := capnp.NewMessage(capnp.SingleSegment(nil))
	if err != nil {
		return nil, err
	}
	list, err := todo.NewRootTodoList(seg)
	if err != nil {
		return nil, err
	}
	todos, err := list.NewTodos(int32(len(args)))
	if err != nil {
		return nil, err
	}
	for i, arg := range args {
		priority, title := parse(arg)
		t := todos.At(i)
		if err := t.SetId(strconv.Itoa(i + 1)); err != nil {
			return nil, err
		}
		if err := t.SetTitle(title); err != nil {
			return nil, err
		}
		t.SetPriority(priority)
	}
	return msg, nil
}

// parse splits "high:Fix the build" into a priority and a title. Without a
// known priority prefix, the whole argument is the title and the priority is
// medium.
func parse(arg string) (common.Priority, string) {
	if name, title, ok := strings.Cut(arg, ":"); ok {
		for _, p := range []common.Priority{common.Priority_low, common.Priority_medium, common.Priority_high} {
			if name == p.String() {
				return p, title
			}
		}
	}
	return common.Priority_medium, arg
}
