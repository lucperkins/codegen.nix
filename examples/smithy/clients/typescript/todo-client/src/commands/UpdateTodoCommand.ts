// smithy-typescript generated code
import type { MetadataBearer as __MetadataBearer } from "@smithy/types";

import { _ep0, _mw0, command } from "../commandBuilder";
import type { UpdateTodoInput, UpdateTodoOutput } from "../models/models_0";
import { UpdateTodo$ } from "../schemas/schemas_0";

/**
 * @public
 */
export type { __MetadataBearer };
/**
 * @public
 *
 * The input for {@link UpdateTodoCommand}.
 */
export interface UpdateTodoCommandInput extends UpdateTodoInput {}
/**
 * @public
 *
 * The output of {@link UpdateTodoCommand}.
 */
export interface UpdateTodoCommandOutput extends UpdateTodoOutput, __MetadataBearer {}

/**
 * @public
 *
 * @example
 * Use a bare-bones client and the command you need to make an API call.
 * ```javascript
 * import { TodosClient, UpdateTodoCommand } from "@acme/todos"; // ES Modules import
 * // const { TodosClient, UpdateTodoCommand } = require("@acme/todos"); // CommonJS import
 * // import type { TodosClientConfig } from "@acme/todos";
 * const config = {}; // type is TodosClientConfig
 * const client = new TodosClient(config);
 * const input = { // UpdateTodoInput
 *   id: "STRING_VALUE", // required
 *   completed: true || false, // required
 * };
 * const command = new UpdateTodoCommand(input);
 * const response = await client.send(command);
 * // { // UpdateTodoOutput
 * //   todo: { // TodoItem
 * //     id: "STRING_VALUE", // required
 * //     title: "STRING_VALUE", // required
 * //     priority: "low" || "medium" || "high", // required
 * //     completed: true || false, // required
 * //     createdAt: new Date("TIMESTAMP"), // required
 * //     dueDate: "STRING_VALUE",
 * //   },
 * // };
 *
 * ```
 *
 * @param UpdateTodoCommandInput - {@link UpdateTodoCommandInput}
 * @returns {@link UpdateTodoCommandOutput}
 * @see {@link UpdateTodoCommandInput} for command's `input` shape.
 * @see {@link UpdateTodoCommandOutput} for command's `response` shape.
 * @see {@link TodosClientResolvedConfig | config} for TodosClient's `config` shape.
 *
 * @throws {@link TodoNotFound} (client fault)
 *
 * @throws {@link ValidationException} (client fault)
 *  A standard error for input validation failures.
 * This should be thrown by services when a member of the input structure
 * falls outside of the modeled or documented constraints.
 *
 * @throws {@link TodosServiceException}
 * <p>Base exception class for all service exceptions from Todos service.</p>
 *
 *
 */
export class UpdateTodoCommand extends command<UpdateTodoCommandInput, UpdateTodoCommandOutput>(
  _ep0,
  _mw0,
  "UpdateTodo",
  UpdateTodo$
) {
  /** @internal type navigation helper, not in runtime. */
  protected declare static __types: {
    api: {
      input: UpdateTodoInput;
      output: UpdateTodoOutput;
    };
    sdk: {
      input: UpdateTodoCommandInput;
      output: UpdateTodoCommandOutput;
    };
  };
}
