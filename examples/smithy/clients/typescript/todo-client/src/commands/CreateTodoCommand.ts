// smithy-typescript generated code
import type { MetadataBearer as __MetadataBearer } from "@smithy/types";

import { _ep0, _mw0, command } from "../commandBuilder";
import type { CreateTodoInput, CreateTodoOutput } from "../models/models_0";
import { CreateTodo$ } from "../schemas/schemas_0";

/**
 * @public
 */
export type { __MetadataBearer };
/**
 * @public
 *
 * The input for {@link CreateTodoCommand}.
 */
export interface CreateTodoCommandInput extends CreateTodoInput {}
/**
 * @public
 *
 * The output of {@link CreateTodoCommand}.
 */
export interface CreateTodoCommandOutput extends CreateTodoOutput, __MetadataBearer {}

/**
 * @public
 *
 * @example
 * Use a bare-bones client and the command you need to make an API call.
 * ```javascript
 * import { TodosClient, CreateTodoCommand } from "@acme/todos"; // ES Modules import
 * // const { TodosClient, CreateTodoCommand } = require("@acme/todos"); // CommonJS import
 * // import type { TodosClientConfig } from "@acme/todos";
 * const config = {}; // type is TodosClientConfig
 * const client = new TodosClient(config);
 * const input = { // CreateTodoInput
 *   title: "STRING_VALUE", // required
 *   priority: "low" || "medium" || "high",
 *   dueDate: "STRING_VALUE",
 * };
 * const command = new CreateTodoCommand(input);
 * const response = await client.send(command);
 * // { // CreateTodoOutput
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
 * @param CreateTodoCommandInput - {@link CreateTodoCommandInput}
 * @returns {@link CreateTodoCommandOutput}
 * @see {@link CreateTodoCommandInput} for command's `input` shape.
 * @see {@link CreateTodoCommandOutput} for command's `response` shape.
 * @see {@link TodosClientResolvedConfig | config} for TodosClient's `config` shape.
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
export class CreateTodoCommand extends command<CreateTodoCommandInput, CreateTodoCommandOutput>(
  _ep0,
  _mw0,
  "CreateTodo",
  CreateTodo$
) {
  /** @internal type navigation helper, not in runtime. */
  protected declare static __types: {
    api: {
      input: CreateTodoInput;
      output: CreateTodoOutput;
    };
    sdk: {
      input: CreateTodoCommandInput;
      output: CreateTodoCommandOutput;
    };
  };
}
