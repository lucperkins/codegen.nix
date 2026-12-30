// smithy-typescript generated code
import type { MetadataBearer as __MetadataBearer } from "@smithy/types";

import { _ep0, _mw0, command } from "../commandBuilder";
import type { DeleteTodoInput, DeleteTodoOutput } from "../models/models_0";
import { DeleteTodo$ } from "../schemas/schemas_0";

/**
 * @public
 */
export type { __MetadataBearer };
/**
 * @public
 *
 * The input for {@link DeleteTodoCommand}.
 */
export interface DeleteTodoCommandInput extends DeleteTodoInput {}
/**
 * @public
 *
 * The output of {@link DeleteTodoCommand}.
 */
export interface DeleteTodoCommandOutput extends DeleteTodoOutput, __MetadataBearer {}

/**
 * @public
 *
 * @example
 * Use a bare-bones client and the command you need to make an API call.
 * ```javascript
 * import { TodosClient, DeleteTodoCommand } from "@acme/todos"; // ES Modules import
 * // const { TodosClient, DeleteTodoCommand } = require("@acme/todos"); // CommonJS import
 * // import type { TodosClientConfig } from "@acme/todos";
 * const config = {}; // type is TodosClientConfig
 * const client = new TodosClient(config);
 * const input = { // DeleteTodoInput
 *   id: "STRING_VALUE", // required
 * };
 * const command = new DeleteTodoCommand(input);
 * const response = await client.send(command);
 * // {};
 *
 * ```
 *
 * @param DeleteTodoCommandInput - {@link DeleteTodoCommandInput}
 * @returns {@link DeleteTodoCommandOutput}
 * @see {@link DeleteTodoCommandInput} for command's `input` shape.
 * @see {@link DeleteTodoCommandOutput} for command's `response` shape.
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
export class DeleteTodoCommand extends command<DeleteTodoCommandInput, DeleteTodoCommandOutput>(
  _ep0,
  _mw0,
  "DeleteTodo",
  DeleteTodo$
) {
  /** @internal type navigation helper, not in runtime. */
  protected declare static __types: {
    api: {
      input: DeleteTodoInput;
      output: {};
    };
    sdk: {
      input: DeleteTodoCommandInput;
      output: DeleteTodoCommandOutput;
    };
  };
}
