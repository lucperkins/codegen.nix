// smithy-typescript generated code
import { createAggregatedClient } from "@smithy/core/client";
import type { HttpHandlerOptions as __HttpHandlerOptions, MetricsRecorder as __MetricsRecorder } from "@smithy/types";

import {
  type CreateTodoCommandInput,
  type CreateTodoCommandOutput,
  CreateTodoCommand,
} from "./commands/CreateTodoCommand";
import {
  type DeleteTodoCommandInput,
  type DeleteTodoCommandOutput,
  DeleteTodoCommand,
} from "./commands/DeleteTodoCommand";
import { type ListTodosCommandInput, type ListTodosCommandOutput, ListTodosCommand } from "./commands/ListTodosCommand";
import {
  type UpdateTodoCommandInput,
  type UpdateTodoCommandOutput,
  UpdateTodoCommand,
} from "./commands/UpdateTodoCommand";
import { TodosClient } from "./TodosClient";

const commands = {
  CreateTodoCommand,
  DeleteTodoCommand,
  ListTodosCommand,
  UpdateTodoCommand,
};

/**
 * @public
 */
export interface TodosRequestOptions extends __HttpHandlerOptions {
  metricsRecorder?: __MetricsRecorder<unknown>;
}

export interface Todos {
  /**
   * @see {@link CreateTodoCommand}
   */
  createTodo(
    args: CreateTodoCommandInput,
    options?: TodosRequestOptions
  ): Promise<CreateTodoCommandOutput>;
  createTodo(
    args: CreateTodoCommandInput,
    cb: (err: any, data?: CreateTodoCommandOutput) => void
  ): void;
  createTodo(
    args: CreateTodoCommandInput,
    options: TodosRequestOptions,
    cb: (err: any, data?: CreateTodoCommandOutput) => void
  ): void;

  /**
   * @see {@link DeleteTodoCommand}
   */
  deleteTodo(
    args: DeleteTodoCommandInput,
    options?: TodosRequestOptions
  ): Promise<DeleteTodoCommandOutput>;
  deleteTodo(
    args: DeleteTodoCommandInput,
    cb: (err: any, data?: DeleteTodoCommandOutput) => void
  ): void;
  deleteTodo(
    args: DeleteTodoCommandInput,
    options: TodosRequestOptions,
    cb: (err: any, data?: DeleteTodoCommandOutput) => void
  ): void;

  /**
   * @see {@link ListTodosCommand}
   */
  listTodos(): Promise<ListTodosCommandOutput>;
  listTodos(
    args: ListTodosCommandInput,
    options?: TodosRequestOptions
  ): Promise<ListTodosCommandOutput>;
  listTodos(
    args: ListTodosCommandInput,
    cb: (err: any, data?: ListTodosCommandOutput) => void
  ): void;
  listTodos(
    args: ListTodosCommandInput,
    options: TodosRequestOptions,
    cb: (err: any, data?: ListTodosCommandOutput) => void
  ): void;

  /**
   * @see {@link UpdateTodoCommand}
   */
  updateTodo(
    args: UpdateTodoCommandInput,
    options?: TodosRequestOptions
  ): Promise<UpdateTodoCommandOutput>;
  updateTodo(
    args: UpdateTodoCommandInput,
    cb: (err: any, data?: UpdateTodoCommandOutput) => void
  ): void;
  updateTodo(
    args: UpdateTodoCommandInput,
    options: TodosRequestOptions,
    cb: (err: any, data?: UpdateTodoCommandOutput) => void
  ): void;
}

/**
 * Keeps a list of things to do.
 * @public
 */
export class Todos extends TodosClient implements Todos {}
createAggregatedClient(commands, Todos);
