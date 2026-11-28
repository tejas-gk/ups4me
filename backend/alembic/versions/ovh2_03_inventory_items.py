"""inventory_items — serial-tracked stock (the core of the supply lifecycle)

Revision ID: ovh2_03_inventory_items
Revises: ovh2_02_product_ledger
Create Date: 2026-08-19 09:40:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh2_03_inventory_items'
down_revision: Union[str, None] = 'ovh2_02_product_ledger'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'inventory_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('product_name', sa.String(length=300), nullable=False),
        sa.Column('ups4me_serial', sa.String(length=100), nullable=True),
        sa.Column('vendor_serial', sa.String(length=100), nullable=True),
        sa.Column('owner_franchise_id', sa.UUID(), nullable=True),
        sa.Column('status', sa.String(length=20), nullable=False, server_default=sa.text("'in_stock'")),
        sa.Column('vendor_warranty_months', sa.Integer(), nullable=True),
        sa.Column('source_purchase_order_id', sa.UUID(), nullable=True),
        sa.Column('order_id', sa.UUID(), nullable=True),
        sa.Column('customer_id', sa.UUID(), nullable=True),
        sa.Column('dispatch_order_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_inventory_items_product_id_products'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['owner_franchise_id'], ['franchises.id'], name=op.f('fk_inventory_items_owner_franchise_id_franchises'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['source_purchase_order_id'], ['purchase_orders.id'], name=op.f('fk_inventory_items_source_purchase_order_id_purchase_orders'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['order_id'], ['orders.id'], name=op.f('fk_inventory_items_order_id_orders'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_inventory_items_customer_id_customers'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_inventory_items')),
    )
    op.create_index(op.f('ix_inventory_items_product_id'), 'inventory_items', ['product_id'])
    op.create_index(op.f('ix_inventory_items_ups4me_serial'), 'inventory_items', ['ups4me_serial'])
    op.create_index(op.f('ix_inventory_items_owner_franchise_id'), 'inventory_items', ['owner_franchise_id'])
    op.create_index(op.f('ix_inventory_items_order_id'), 'inventory_items', ['order_id'])
    op.create_index(op.f('ix_inventory_items_dispatch_order_id'), 'inventory_items', ['dispatch_order_id'])
    op.create_index('ix_inventory_items_owner_product_status', 'inventory_items', ['owner_franchise_id', 'product_id', 'status'])


def downgrade() -> None:
    op.drop_index('ix_inventory_items_owner_product_status', table_name='inventory_items')
    op.drop_index(op.f('ix_inventory_items_dispatch_order_id'), table_name='inventory_items')
    op.drop_index(op.f('ix_inventory_items_order_id'), table_name='inventory_items')
    op.drop_index(op.f('ix_inventory_items_owner_franchise_id'), table_name='inventory_items')
    op.drop_index(op.f('ix_inventory_items_ups4me_serial'), table_name='inventory_items')
    op.drop_index(op.f('ix_inventory_items_product_id'), table_name='inventory_items')
    op.drop_table('inventory_items')
