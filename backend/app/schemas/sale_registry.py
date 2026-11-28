from __future__ import annotations

import uuid

from pydantic import BaseModel


class SaleRegistryRow(BaseModel):
    """One product that has been sold, with its total units sold in scope."""
    product_id: uuid.UUID
    code: str
    name: str
    type_name: str | None = None
    units_sold: int


class SaleRegistryCustomerRow(BaseModel):
    """A customer who owns a given product, with coverage status."""
    customer_id: uuid.UUID
    code: str | None = None
    name: str
    phone: str | None = None
    units: int
    in_warranty: bool
    amc_active: bool
    latest_order_number: str | None = None
    latest_invoice_number: str | None = None
