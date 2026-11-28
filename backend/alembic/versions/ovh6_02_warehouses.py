"""warehouse master list + warehouse_id on purchase orders and dispatches

A warehouse is reference data only — stock stays one central pool and nothing is
scoped to a warehouse. The FKs are SET NULL so removing a warehouse never touches
the address already stamped on a historical document.

Revision ID: ovh6_02_warehouses
Revises: ovh6_01_uat_round1
"""

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = "ovh6_02_warehouses"
down_revision: Union[str, None] = "ovh6_01_uat_round1"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "warehouses",
        sa.Column("id", sa.UUID(as_uuid=True), primary_key=True),
        sa.Column("code", sa.String(length=60), nullable=False),
        sa.Column("name", sa.String(length=200), nullable=False),
        sa.Column("address", sa.String(length=500), nullable=True),
        sa.Column("contact_person", sa.String(length=200), nullable=True),
        sa.Column("phone", sa.String(length=50), nullable=True),
        sa.Column("email", sa.String(length=255), nullable=True),
        sa.Column("gstin", sa.String(length=20), nullable=True),
        sa.Column("pan", sa.String(length=15), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("true")),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")
        ),
        sa.Column(
            "updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")
        ),
    )
    op.create_index("ix_warehouses_code", "warehouses", ["code"], unique=True)

    for table in ("purchase_orders", "dispatch_orders"):
        op.add_column(table, sa.Column("warehouse_id", sa.UUID(as_uuid=True), nullable=True))
        op.create_foreign_key(
            f"fk_{table}_warehouse_id",
            table,
            "warehouses",
            ["warehouse_id"],
            ["id"],
            ondelete="SET NULL",
        )
        op.create_index(f"ix_{table}_warehouse_id", table, ["warehouse_id"])


def downgrade() -> None:
    for table in ("purchase_orders", "dispatch_orders"):
        op.drop_index(f"ix_{table}_warehouse_id", table_name=table)
        op.drop_constraint(f"fk_{table}_warehouse_id", table, type_="foreignkey")
        op.drop_column(table, "warehouse_id")
    op.drop_index("ix_warehouses_code", table_name="warehouses")
    op.drop_table("warehouses")
