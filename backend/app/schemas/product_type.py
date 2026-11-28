from __future__ import annotations

import uuid
from typing import Any

from typing import Annotated

from app.core.validators import validate_code
from pydantic import BeforeValidator, BaseModel, ConfigDict, Field

from app.models.product_type import FieldDataType, FieldGroup



def _optional_code(label: str, *, max_length: int):
    """Blank prefix is allowed (it is optional); anything present must be alphanumeric."""
    check = validate_code(label, max_length=max_length)
    return lambda v: None if v is None or (isinstance(v, str) and not v.strip()) else check(v)


class ProductTypeFieldIn(BaseModel):
    group: FieldGroup = FieldGroup.REQUIREMENT
    name: str = Field(min_length=1, max_length=120)
    datatype: FieldDataType = FieldDataType.TEXT
    options: list[str] = Field(default_factory=list)  # dropdown option values
    routing: dict[str, Any] = Field(default_factory=dict)  # condition→role config
    required: bool = False
    sort: int = 0


class ProductTypeFieldOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    group: str
    name: str
    datatype: str
    options: list[Any]
    routing: dict[str, Any]
    required: bool
    sort: int


class ProductTypeIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    # Alphanumeric prefix for auto product codes (<PREFIX>-00001). Blank → "PRD".
    prefix: Annotated[
        str | None, BeforeValidator(_optional_code("Code prefix", max_length=8))
    ] = None
    qty_enabled: bool = True
    is_active: bool = True
    sort: int = 0
    fields: list[ProductTypeFieldIn] = Field(default_factory=list)


class ProductTypeOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    name: str
    prefix: str | None
    qty_enabled: bool
    is_active: bool
    sort: int
    fields: list[ProductTypeFieldOut]
