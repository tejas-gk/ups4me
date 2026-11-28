"""order_product_serials + invoice kind/order_id-nullable + invoice_line serials

Revision ID: e8f9a0b1c2d3
Revises: d7e8f9a0b1c2
Create Date: 2026-08-18 06:40:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'e8f9a0b1c2d3'
down_revision: Union[str, None] = 'd7e8f9a0b1c2'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- invoices: kind + order-less (warranty/amc) support ---
    op.add_column(
        'invoices',
        sa.Column('kind', sa.String(length=20), server_default=sa.text("'sale'"), nullable=False),
    )
    op.create_index(op.f('ix_invoices_kind'), 'invoices', ['kind'])
    op.alter_column('invoices', 'order_id', existing_type=sa.UUID(), nullable=True)

    # --- invoice_lines: per-unit UPS4ME serials ---
    op.add_column(
        'invoice_lines',
        sa.Column('ups4me_serials', postgresql.JSONB(astext_type=sa.Text()),
                  server_default=sa.text("'[]'::jsonb"), nullable=False),
    )

    # --- order_product_serials: one row per physical unit ---
    op.create_table(
        'order_product_serials',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('order_id', sa.UUID(), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=True),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('product_name', sa.String(length=300), nullable=True),
        sa.Column('unit_index', sa.Integer(), nullable=False),
        sa.Column('ups4me_serial', sa.String(length=100), nullable=True),
        sa.Column('vendor_serial', sa.String(length=100), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['order_id'], ['orders.id'], name=op.f('fk_order_product_serials_order_id_orders'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_order_product_serials_customer_id_customers'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_order_product_serials_product_id_products'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_order_product_serials')),
    )
    op.create_index(op.f('ix_order_product_serials_order_id'), 'order_product_serials', ['order_id'])
    op.create_index(op.f('ix_order_product_serials_customer_id'), 'order_product_serials', ['customer_id'])
    op.create_index(op.f('ix_order_product_serials_ups4me_serial'), 'order_product_serials', ['ups4me_serial'])


def downgrade() -> None:
    op.drop_index(op.f('ix_order_product_serials_ups4me_serial'), table_name='order_product_serials')
    op.drop_index(op.f('ix_order_product_serials_customer_id'), table_name='order_product_serials')
    op.drop_index(op.f('ix_order_product_serials_order_id'), table_name='order_product_serials')
    op.drop_table('order_product_serials')
    op.drop_column('invoice_lines', 'ups4me_serials')
    op.alter_column('invoices', 'order_id', existing_type=sa.UUID(), nullable=False)
    op.drop_index(op.f('ix_invoices_kind'), table_name='invoices')
    op.drop_column('invoices', 'kind')
