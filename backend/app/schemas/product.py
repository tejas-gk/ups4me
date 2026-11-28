from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field
from app.core.validators import HsnOpt

# Warranty rule on the product master (spec: "Warranty Rules (Onsite / Offsite)"):
# onsite = a technician visits; offsite = the unit is brought in. Copied onto each
# warranty at registration (the warranty itself can still be overridden).
WarrantyCoverageRule = Literal["onsite", "offsite"]


class ProductCreate(BaseModel):
    # `code` is auto-generated from the product type's prefix (<PREFIX>-00001).
    name: str = Field(min_length=1, max_length=200)
    product_type_id: uuid.UUID | None = None
    model: str | None = Field(default=None, max_length=120)
    description: str | None = Field(default=None, max_length=1000)
    hsn_code: HsnOpt = None
    is_own_brand: bool = True
    brand: str | None = Field(default=None, max_length=120)
    mrp: float = Field(ge=0)
    # None → use the company-wide GST rate at pricing time.
    gst_percent: float | None = Field(default=None, ge=0, le=100)
    franchise_price: float | None = Field(default=None, ge=0)
    current_stock: int = Field(default=0, ge=0)
    warranty_months: int = Field(default=24, ge=0, le=120)
    vendor_warranty_months: int | None = Field(default=None, ge=0, le=240)
    warranty_coverage: WarrantyCoverageRule = "onsite"
    warranty_discount_percent: float | None = Field(default=None, ge=0, le=100)
    amc_discount_percent: float | None = Field(default=None, ge=0, le=100)
    values: dict[str, Any] = Field(default_factory=dict)
    is_active: bool = True


class ProductUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    product_type_id: uuid.UUID | None = None
    model: str | None = Field(default=None, max_length=120)
    description: str | None = Field(default=None, max_length=1000)
    hsn_code: HsnOpt = None
    is_own_brand: bool | None = None
    brand: str | None = Field(default=None, max_length=120)
    mrp: float | None = Field(default=None, ge=0)
    gst_percent: float | None = Field(default=None, ge=0, le=100)
    franchise_price: float | None = Field(default=None, ge=0)
    current_stock: int | None = Field(default=None, ge=0)
    warranty_months: int | None = Field(default=None, ge=0, le=120)
    vendor_warranty_months: int | None = Field(default=None, ge=0, le=240)
    warranty_coverage: WarrantyCoverageRule | None = None
    warranty_discount_percent: float | None = Field(default=None, ge=0, le=100)
    amc_discount_percent: float | None = Field(default=None, ge=0, le=100)
    values: dict[str, Any] | None = None
    is_active: bool | None = None


class ProductOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    code: str
    name: str
    product_type_id: uuid.UUID | None
    model: str | None
    description: str | None
    hsn_code: str | None
    is_own_brand: bool
    brand: str | None
    mrp: float
    gst_percent: float | None
    franchise_price: float | None
    current_stock: int
    warranty_months: int
    vendor_warranty_months: int | None
    warranty_coverage: str = "onsite"
    warranty_discount_percent: float | None
    amc_discount_percent: float | None
    values: dict[str, Any]
    is_active: bool
    archived_at: datetime | None = None
