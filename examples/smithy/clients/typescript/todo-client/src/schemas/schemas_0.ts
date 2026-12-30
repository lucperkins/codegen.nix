const _CT = "CreateTodo";
const _CTI = "CreateTodoInput";
const _CTO = "CreateTodoOutput";
const _DT = "DeleteTodo";
const _DTI = "DeleteTodoInput";
const _DTO = "DeleteTodoOutput";
const _LT = "ListTodos";
const _LTI = "ListTodosInput";
const _LTO = "ListTodosOutput";
const _TI = "TodoItem";
const _TIo = "TodoItems";
const _TNF = "TodoNotFound";
const _UT = "UpdateTodo";
const _UTI = "UpdateTodoInput";
const _UTO = "UpdateTodoOutput";
const _VE = "ValidationException";
const _VEF = "ValidationExceptionField";
const _VEFL = "ValidationExceptionFieldList";
const _c = "client";
const _cA = "createdAt";
const _co = "completed";
const _dD = "dueDate";
const _e = "error";
const _fL = "fieldList";
const _h = "http";
const _hE = "httpError";
const _i = "id";
const _m = "message";
const _p = "priority";
const _pa = "path";
const _s = "smithy.ts.sdk.synthetic.acme.todo";
const _t = "title";
const _to = "todo";
const _tod = "todos";
const n0 = "acme.todo";
const n1 = "smithy.framework";

// smithy-typescript generated code
import { TypeRegistry } from "@smithy/core/schema";
import type { StaticErrorSchema, StaticListSchema, StaticOperationSchema, StaticStructureSchema } from "@smithy/types";

import { TodoNotFound, ValidationException } from "../models/errors";
import { TodosServiceException } from "../models/TodosServiceException";

/* eslint no-var: 0 */
const _s_registry = new TypeRegistry(_s);
export var TodosServiceException$: StaticErrorSchema = [-3, _s, "TodosServiceException", 0, [], []];
_s_registry.registerError(TodosServiceException$, TodosServiceException);
const n0_registry = new TypeRegistry(n0);
const n1_registry = new TypeRegistry(n1);
export var TodoNotFound$: StaticErrorSchema = [-3, n0, _TNF,
  { [_e]: _c, [_hE]: 404 },
  [_m],
  [0], 1
];
n0_registry.registerError(TodoNotFound$, TodoNotFound);
export var ValidationException$: StaticErrorSchema = [-3, n1, _VE,
  { [_e]: _c },
  [_m, _fL],
  [0, () => ValidationExceptionFieldList], 1
];
n1_registry.registerError(ValidationException$, ValidationException);
/**
 * TypeRegistry instances containing modeled errors.
 * @internal
 *
 */
export const errorTypeRegistries = [
  _s_registry,
  n0_registry,
  n1_registry,
]
export var CreateTodoInput$: StaticStructureSchema = [3, n0, _CTI,
  0,
  [_t, _p, _dD],
  [0, 0, 0], 1
];
export var CreateTodoOutput$: StaticStructureSchema = [3, n0, _CTO,
  0,
  [_to],
  [() => TodoItem$], 1
];
export var DeleteTodoInput$: StaticStructureSchema = [3, n0, _DTI,
  0,
  [_i],
  [[0, 1]], 1
];
export var DeleteTodoOutput$: StaticStructureSchema = [3, n0, _DTO,
  0,
  [],
  []
];
export var ListTodosInput$: StaticStructureSchema = [3, n0, _LTI,
  0,
  [],
  []
];
export var ListTodosOutput$: StaticStructureSchema = [3, n0, _LTO,
  0,
  [_tod],
  [() => TodoItems], 1
];
export var TodoItem$: StaticStructureSchema = [3, n0, _TI,
  0,
  [_i, _t, _p, _co, _cA, _dD],
  [0, 0, 0, 2, 4, 0], 5
];
export var UpdateTodoInput$: StaticStructureSchema = [3, n0, _UTI,
  0,
  [_i, _co],
  [[0, 1], 2], 2
];
export var UpdateTodoOutput$: StaticStructureSchema = [3, n0, _UTO,
  0,
  [_to],
  [() => TodoItem$], 1
];
export var ValidationExceptionField$: StaticStructureSchema = [3, n1, _VEF,
  0,
  [_pa, _m],
  [0, 0], 2
];
var TodoItems: StaticListSchema = [1, n0, _TIo,
  0, () => TodoItem$
];
var ValidationExceptionFieldList: StaticListSchema = [1, n1, _VEFL,
  0, () => ValidationExceptionField$
];
export var CreateTodo$: StaticOperationSchema = [9, n0, _CT,
  { [_h]: ["POST", "/todos", 201] }, () => CreateTodoInput$, () => CreateTodoOutput$
];
export var DeleteTodo$: StaticOperationSchema = [9, n0, _DT,
  { [_h]: ["DELETE", "/todos/{id}", 204] }, () => DeleteTodoInput$, () => DeleteTodoOutput$
];
export var ListTodos$: StaticOperationSchema = [9, n0, _LT,
  { [_h]: ["GET", "/todos", 200] }, () => ListTodosInput$, () => ListTodosOutput$
];
export var UpdateTodo$: StaticOperationSchema = [9, n0, _UT,
  { [_h]: ["PATCH", "/todos/{id}", 200] }, () => UpdateTodoInput$, () => UpdateTodoOutput$
];
