from __future__ import annotations

import datetime
from collections.abc import Mapping
from typing import Any, Self, TypeVar

from attrs import define as _attrs_define
from attrs import field as _attrs_field

from ..models.priority import Priority
from ..types import UNSET, Unset

T = TypeVar("T", bound="Todo")


@_attrs_define
class Todo:
    """Something to do.

    Attributes:
        id (str): The todo's ID, assigned by the server.
        title (str): What to do.
        completed (bool): Whether it's done.
        priority (Priority): How urgent something is.
        created_at (datetime.datetime): When the todo was created.
        due_date (datetime.date | Unset): When the todo is due, if it has a due date.
    """

    id: str
    title: str
    completed: bool
    priority: Priority
    created_at: datetime.datetime
    due_date: datetime.date | Unset = UNSET
    additional_properties: dict[str, Any] = _attrs_field(init=False, factory=dict)

    def to_dict(self) -> dict[str, Any]:
        id = self.id

        title = self.title

        completed = self.completed

        priority = self.priority.value

        created_at = self.created_at.isoformat()

        due_date: str | Unset = UNSET
        if not isinstance(self.due_date, Unset):
            due_date = self.due_date.isoformat()

        field_dict: dict[str, Any] = {}
        field_dict.update(self.additional_properties)
        field_dict.update(
            {
                "id": id,
                "title": title,
                "completed": completed,
                "priority": priority,
                "createdAt": created_at,
            }
        )
        if due_date is not UNSET:
            field_dict["dueDate"] = due_date

        return field_dict

    @classmethod
    def from_dict(cls, src_dict: Mapping[str, Any]) -> Self:
        d = dict(src_dict)
        id = d.pop("id")

        title = d.pop("title")

        completed = d.pop("completed")

        priority = Priority(d.pop("priority"))

        created_at = datetime.datetime.fromisoformat(d.pop("createdAt"))

        _due_date = d.pop("dueDate", UNSET)
        due_date: datetime.date | Unset
        if isinstance(_due_date, Unset):
            due_date = UNSET
        else:
            due_date = datetime.date.fromisoformat(_due_date)

        todo = cls(
            id=id,
            title=title,
            completed=completed,
            priority=priority,
            created_at=created_at,
            due_date=due_date,
        )

        todo.additional_properties = d
        return todo

    @property
    def additional_keys(self) -> list[str]:
        return list(self.additional_properties.keys())

    def __getitem__(self, key: str) -> Any:
        return self.additional_properties[key]

    def __setitem__(self, key: str, value: Any) -> None:
        self.additional_properties[key] = value

    def __delitem__(self, key: str) -> None:
        del self.additional_properties[key]

    def __contains__(self, key: str) -> bool:
        return key in self.additional_properties
