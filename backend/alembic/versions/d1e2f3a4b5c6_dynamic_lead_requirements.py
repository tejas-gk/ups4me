"""dynamic lead requirements: product_type_id + values; drop ups/battery specs
and leads.delivery_within_days

Revision ID: d1e2f3a4b5c6
Revises: c0d1e2f3a4b5
Create Date: 2026-08-17 18:10:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'd1e2f3a4b5c6'
down_revision: Union[str, None] = 'c0d1e2f3a4b5'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- lead_requirement_items: EAV-style dynamic requirement lines ---
    op.add_column(
        'lead_requirement_items',
        sa.Column('product_type_id', sa.UUID(), nullable=True),
    )
    op.add_column(
        'lead_requirement_items',
        sa.Column('product_type_name', sa.String(length=120), nullable=True),
    )
    op.add_column(
        'lead_requirement_items',
        sa.Column(
            'values', postgresql.JSONB(astext_type=sa.Text()),
            server_default=sa.text("'{}'::jsonb"), nullable=False,
        ),
    )
    op.create_index(
        op.f('ix_lead_requirement_items_product_type_id'),
        'lead_requirement_items', ['product_type_id'],
    )
    op.create_foreign_key(
        op.f('fk_lead_requirement_items_product_type_id_product_types'),
        'lead_requirement_items', 'product_types',
        ['product_type_id'], ['id'], ondelete='SET NULL',
    )
    # Drop the old hardcoded UPS/Battery spec columns (forward-only; existing dev
    # rows lose their spec data — acceptable locally per the overhaul plan).
    op.drop_column('lead_requirement_items', 'item_type')
    op.drop_column('lead_requirement_items', 'ups_capacity_kva')
    op.drop_column('lead_requirement_items', 'ups_voltage')
    op.drop_column('lead_requirement_items', 'battery_ah')

    # --- leads: drop delivery_within_days (moves to the quotation) ---
    op.drop_column('leads', 'delivery_within_days')


def downgrade() -> None:
    op.add_column('leads', sa.Column('delivery_within_days', sa.Integer(), nullable=True))

    op.add_column(
        'lead_requirement_items',
        sa.Column('battery_ah', sa.Numeric(precision=8, scale=2), nullable=True),
    )
    op.add_column(
        'lead_requirement_items',
        sa.Column('ups_voltage', sa.String(length=20), nullable=True),
    )
    op.add_column(
        'lead_requirement_items',
        sa.Column('ups_capacity_kva', sa.Numeric(precision=8, scale=2), nullable=True),
    )
    op.add_column(
        'lead_requirement_items',
        sa.Column('item_type', sa.String(length=20), nullable=False, server_default='ups'),
    )
    op.alter_column('lead_requirement_items', 'item_type', server_default=None)

    op.drop_constraint(
        op.f('fk_lead_requirement_items_product_type_id_product_types'),
        'lead_requirement_items', type_='foreignkey',
    )
    op.drop_index(
        op.f('ix_lead_requirement_items_product_type_id'),
        table_name='lead_requirement_items',
    )
    op.drop_column('lead_requirement_items', 'values')
    op.drop_column('lead_requirement_items', 'product_type_name')
    op.drop_column('lead_requirement_items', 'product_type_id')
