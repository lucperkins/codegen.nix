// smithy-typescript generated code
import type { MetadataBearer as __MetadataBearer } from "@smithy/types";

import { _ep0, _mw0, command } from "../commandBuilder";
import type { ListTodosInput, ListTodosOutput } from "../models/models_0";
import { ListTodos$ } from "../schemas/schemas_0";

/**
 * @public
 */
export type { __MetadataBearer };
/**
 * @public
 *
 * The input for {@link ListTodosCommand}.
 */
export interface ListTodosCommandInput extends ListTodosInput {}
/**
 * @public
 *
 * The output of {@link ListTodosCommand}.
 */
export interface ListTodosCommandOutput extends ListTodosOutput, __MetadataBearer {}

/**
 * @public
 *
 * @example
 * Use a bare-bones client and the command you need to make an API call.
 * ```javascript
 * import { TodosClient, ListTodosCommand } from "@acme/todos"; // ES Modules import
 * // const { TodosClient, ListTodosCommand } = require("@acme/todos"); // CommonJS import
 * // import type { TodosClientConfig } from "@acme/todos";
 * const config = {}; // type is TodosClientConfig
 * const client = new TodosClient(config);
 * const input = {};
 * const command = new ListTodosCommand(input);
 * const response = await client.send(command);
 * // { // ListTodosOutput
 * //   todos: [ // TodoItems // required
 * //     { // TodoItem
 * //       id: "STRING_VALUE", // required
 * //       title: "STRING_VALUE", // required
 * //       priority: "low" || "medium" || "high", // required
 * //       completed: true || false, // required
 * //       createdAt: new Date("TIMESTAMP"), // required
 * //       dueDate: "STRING_VALUE",
 * //     },
 * //   ],
 * // };
 *
 * ```
 *
 * @param ListTodosCommandInput - {@link ListTodosCommandInput}
 * @returns {@link ListTodosCommandOutput}
 * @see {@link ListTodosCommandInput} for command's `input` shape.
 * @see {@link ListTodosCommandOutput} for command's `response` shape.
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
export class ListTodosCommand extends command<ListTodosCommandInput, ListTodosCommandOutput>(
  _ep0,
  _mw0,
  "ListTodos",
  ListTodos$
) {
  /** @internal type navigation helper, not in runtime. */
  protected declare static __types: {
    api: {
      input: {};
      output: ListTodosOutput;
    };
    sdk: {
      input: ListTodosCommandInput;
      output: ListTodosCommandOutput;
    };
  };
}
