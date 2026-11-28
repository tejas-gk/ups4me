from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.models.inventory_item_media import InventoryItemMediaKind


class ProductBrief(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    code: str
    name: str


class StockLevelOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    franchise_id: uuid.UUID
    product_id: uuid.UUID
    quantity: int
    product: ProductBrief


class InventoryItemOut(BaseModel):
    """One serial-tracked physical unit."""
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    product_id: uuid.UUID | None
    product_name: str
    ups4me_serial: str | None
    vendor_serial: str | None
    owner_franchise_id: uuid.UUID | None
    status: str
    vendor_warranty_months: int | None


class StockOverviewRow(BaseModel):
    """Complete on-hand for one product: in-stock tagged + untagged + faulty."""
    product_id: uuid.UUID | None
    product_name: str
    product_code: str | None = None
    tagged: int
    untagged: int
    faulty: int
    total: int


class StockDispatchItem(BaseModel):
    product_id: uuid.UUID
    quantity: int = Field(ge=1)


class StockDispatchIn(BaseModel):
    """Warehouse moves central on-hand → a franchise's sellable stock."""
    franchise_id: uuid.UUID
    items: list[StockDispatchItem] = Field(min_length=1)


# --- Demand / fulfilment view (warehouse) ---
class DemandProductRow(BaseModel):
    product_id: uuid.UUID
    product_name: str
    central_stock: int


class DemandFranchiseRow(BaseModel):
    franchise_id: uuid.UUID
    franchise_name: str
    product_id: uuid.UUID
    product_name: str
    on_hand: int  # can be negative when oversold


class DemandOut(BaseModel):
    central_low: list[DemandProductRow]      # central items at/under the low threshold
    franchise_low: list[DemandFranchiseRow]  # franchise stock low/negative (needs dispatch)


# --- Serial tagging (optional serialization flow) ---
class InventoryTagIn(BaseModel):
    ups4me_serial: str = Field(min_length=1, max_length=100)
    vendor_serial: str | None = Field(default=None, max_length=100)


class UntaggedGroupOut(BaseModel):
    product_id: uuid.UUID | None
    product_name: str
    count: int


class InventoryItemMediaIn(BaseModel):
    """Attach a label or product photo to ONE serialised unit. Optional — tagging
    never blocks on a photo; re-uploading the same kind replaces it."""

    kind: InventoryItemMediaKind
    content_type: str | None = Field(default="image/png", max_length=60)
    data_base64: str


class InventoryItemMediaOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    inventory_item_id: uuid.UUID
    kind: str
    content_type: str
    created_at: datetime
