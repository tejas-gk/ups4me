from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import ForeignKey, Index, Integer, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base
from app.db.mixins import TimestampMixin, UUIDPkMixin


class InventoryStatus(StrEnum):
    """Lifecycle of one physical unit."""

    IN_STOCK = "in_stock"      # available at its owner (HO warehouse or a franchisee)
    RESERVED = "reserved"      # picked for a dispatch, not yet shipped
    IN_TRANSIT = "in_transit"  # dispatched, awaiting franchisee receipt
    ALLOCATED = "allocated"    # allocated to a customer order, invoice not yet generated
    SOLD = "sold"              # invoiced to a customer
    RETURNED = "returned"      # returned / written off / discarded
    FAULTY = "faulty"          # returned faulty spare part — excluded from picks until fixed


class InventoryItem(UUIDPkMixin, TimestampMixin, Base):
    """One physical unit, serial-tracked from vendor procurement to customer sale.

    Owner is the HO warehouse (``owner_franchise_id`` NULL) or a franchisee. Stock
    counts (``Product.current_stock`` for HO, ``StockLevel.quantity`` per franchise)
    are denormalized caches kept in sync with the count of ``in_stock`` items here.
    """

    __tablename__ = "inventory_items"
    __table_args__ = (
        Index("ix_inventory_items_owner_product_status", "owner_franchise_id", "product_id", "status"),
    )

    product_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("products.id", ondelete="SET NULL"), nullable=True, index=True
    )
    product_name: Mapped[str] = mapped_column(String(300), nullable=False)
    ups4me_serial: Mapped[str | None] = mapped_column(String(100), nullable=True, index=True)
    vendor_serial: Mapped[str | None] = mapped_column(String(100), nullable=True)

    # NULL = HO warehouse; else the owning franchisee.
    owner_franchise_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("franchises.id", ondelete="CASCADE"), nullable=True, index=True
    )
    status: Mapped[str] = mapped_column(
        String(20), default=InventoryStatus.IN_STOCK.value, nullable=False
    )
    vendor_warranty_months: Mapped[int | None] = mapped_column(Integer, nullable=True)

    # Provenance / current linkage (all optional).
    source_purchase_order_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("purchase_orders.id", ondelete="SET NULL"), nullable=True
    )
    order_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("orders.id", ondelete="SET NULL"), nullable=True, index=True
    )
    customer_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("customers.id", ondelete="SET NULL"), nullable=True
    )
    # A spare part consumed on a service (set when a spare-part request is fulfilled).
    service_request_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("service_requests.id", ondelete="SET NULL"), nullable=True, index=True
    )
    # Set in Phase 5 (dispatch) via migration ovh2_04; plain column here.
    dispatch_order_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), nullable=True, index=True
    )
