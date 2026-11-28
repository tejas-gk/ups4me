"""code counters, product-type prefix, customer code, nullable product GST,
PO-line GST, lead inquiry_date, invoice ship-to address

Revision ID: ovh3_03_codes_gst_addr
Revises: ovh3_02_amc_backfill
Create Date: 2026-08-31 10:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'ovh3_03_codes_gst_addr'
down_revision: Union[str, None] = 'ovh3_02_amc_backfill'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Concurrency-safe per-scope counter table (replaces count()+1 numbering).
    op.create_table(
        'code_counters',
        sa.Column('scope_key', sa.String(length=80), nullable=False),
        sa.Column('next_value', sa.Integer(), nullable=False),
        sa.PrimaryKeyConstraint('scope_key', name=op.f('pk_code_counters')),
    )

    # Product-type code prefix (products coded <PREFIX>-00001).
    op.add_column('product_types', sa.Column('prefix', sa.String(length=8), nullable=True))

    # Auto per-franchise customer code (new records only → nullable, no backfill).
    op.add_column('customers', sa.Column('code', sa.String(length=40), nullable=True))
    op.create_index(op.f('ix_customers_code'), 'customers', ['code'], unique=False)
    op.create_unique_constraint(op.f('uq_customers_code'), 'customers', ['code'])

    # Per-product GST becomes optional (NULL → company-wide rate at pricing time).
    op.alter_column('products', 'gst_percent', existing_type=sa.Numeric(5, 2), nullable=True)

    # Per-line input GST% on purchase orders (unit_cost stays GST-exclusive).
    op.add_column('purchase_order_lines', sa.Column('gst_percent', sa.Numeric(5, 2), nullable=True))

    # Editable business "Inquiry Date" on leads (defaults to creation time).
    op.add_column(
        'leads',
        sa.Column('inquiry_date', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=True),
    )

    # Ship-To (delivery) address snapshot on invoices.
    op.add_column('invoices', sa.Column('ship_to_address', sa.String(length=500), nullable=True))


def downgrade() -> None:
    op.drop_column('invoices', 'ship_to_address')
    op.drop_column('leads', 'inquiry_date')
    op.drop_column('purchase_order_lines', 'gst_percent')
    op.alter_column('products', 'gst_percent', existing_type=sa.Numeric(5, 2), nullable=False)
    op.drop_constraint(op.f('uq_customers_code'), 'customers', type_='unique')
    op.drop_index(op.f('ix_customers_code'), table_name='customers')
    op.drop_column('customers', 'code')
    op.drop_column('product_types', 'prefix')
    op.drop_table('code_counters')
