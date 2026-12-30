// smithy-typescript generated code
import type { Priority } from "./enums";

/**
 * @public
 */
export interface CreateTodoInput {
  title: string | undefined;
  priority?: Priority | undefined;
  /**
   * A calendar date, such as 2027-01-15.
   * @public
   */
  dueDate?: string | undefined;
}

/**
 * @public
 */
export interface TodoItem {
  id: string | undefined;
  title: string | undefined;
  priority: Priority | undefined;
  completed: boolean | undefined;
  createdAt: Date | undefined;
  /**
   * A calendar date, such as 2027-01-15.
   * @public
   */
  dueDate?: string | undefined;
}

/**
 * @public
 */
export interface CreateTodoOutput {
  todo: TodoItem | undefined;
}

/**
 * Describes one specific validation failure for an input member.
 * @public
 */
export interface ValidationExceptionField {
  /**
   * A JSONPointer expression to the structure member whose value failed to satisfy the modeled constraints.
   * @public
   */
  path: string | undefined;

  /**
   * A detailed description of the validation failure.
   * @public
   */
  message: string | undefined;
}

/**
 * @public
 */
export interface DeleteTodoInput {
  id: string | undefined;
}

/**
 * @public
 */
export interface DeleteTodoOutput {}

/**
 * @public
 */
export interface ListTodosInput {}

/**
 * @public
 */
export interface ListTodosOutput {
  todos: TodoItem[] | undefined;
}

/**
 * @public
 */
export interface UpdateTodoInput {
  id: string | undefined;
  completed: boolean | undefined;
}

/**
 * @public
 */
export interface UpdateTodoOutput {
  todo: TodoItem | undefined;
}
