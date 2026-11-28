"""per-unit label/product photos + order-level shipment photos

The label and product shots belonged to the unit, not the paperwork, so they move
to `inventory_item_media` (at most one of each kind per unit, both optional).
Purchase orders and dispatches keep a single uncapped "shipment photo" kind
instead. Existing rows are RELABELLED rather than dropped: a PO's old
label/product photos and a dispatch's cargo photos become shipment photos, so
historical evidence still satisfies the min-2 gate and nothing is lost.

Revision ID: ovh6_03_unit_media
Revises: ovh6_02_warehouses
"""

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "ovh6_03_unit_media"
down_revision: Union[str, None] = "ovh6_02_warehouses"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "inventory_item_media",
        sa.Column("id", sa.UUID(as_uuid=True), primary_key=True),
        sa.Column("inventory_item_id", sa.UUID(as_uuid=True), nullable=False),
        sa.Column("kind", sa.String(length=20), nullable=False),
        sa.Column("content_type", sa.String(length=60), nullable=False, server_default="image/png"),
        sa.Column("data", sa.LargeBinary(), nullable=False),
        sa.Column("created_by_id", sa.UUID(as_uuid=True), nullable=True),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")
        ),
        sa.ForeignKeyConstraint(["inventory_item_id"], ["inventory_items.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["created_by_id"], ["users.id"], ondelete="SET NULL"),
        sa.UniqueConstraint("inventory_item_id", "kind", name="uq_inventory_item_media_kind"),
    )
    op.create_index(
        "ix_inventory_item_media_inventory_item_id",
        "inventory_item_media",
        ["inventory_item_id"],
    )

    # Relabel existing order-level evidence so the new min-2 shipment-photo gate
    # is satisfied by photos that were already captured.
    op.execute(
        "UPDATE po_media SET kind = 'shipment_photo' "
        "WHERE kind IN ('label_photo', 'product_photo')"
    )
    op.execute("UPDATE dispatch_media SET kind = 'shipment_photo' WHERE kind = 'cargo_photo'")


def downgrade() -> None:
    # The original label/product split cannot be recovered once merged, so the
    # relabelled rows all go back as product photos / cargo photos.
    op.execute("UPDATE dispatch_media SET kind = 'cargo_photo' WHERE kind = 'shipment_photo'")
    op.execute("UPDATE po_media SET kind = 'product_photo' WHERE kind = 'shipment_photo'")
    op.drop_index("ix_inventory_item_media_inventory_item_id", table_name="inventory_item_media")
    op.drop_table("inventory_item_media")
