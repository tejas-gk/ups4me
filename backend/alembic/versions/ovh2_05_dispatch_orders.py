"""dispatch_orders + dispatch_order_lines + dispatch_media; inventory_items.dispatch_order_id FK

Revision ID: ovh2_05_dispatch_orders
Revises: ovh2_04_po_obtain
Create Date: 2026-08-19 10:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'ovh2_05_dispatch_orders'
down_revision: Union[str, None] = 'ovh2_04_po_obtain'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'dispatch_orders',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('dispatch_number', sa.String(length=40), nullable=False),
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False, server_default=sa.text("'requested'")),
        sa.Column('courier_name', sa.String(length=120), nullable=True),
        sa.Column('transporter_name', sa.String(length=120), nullable=True),
        sa.Column('transport_number', sa.String(length=120), nullable=True),
        sa.Column('expected_delivery', sa.Date(), nullable=True),
        sa.Column('received_by', sa.String(length=200), nullable=True),
        sa.Column('damage_report', sa.String(length=1000), nullable=True),
        sa.Column('receipt_notes', sa.String(length=1000), nullable=True),
        sa.Column('requested_by_id', sa.UUID(), nullable=True),
        sa.Column('approved_by_id', sa.UUID(), nullable=True),
        sa.Column('dispatched_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('received_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('data', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_dispatch_orders_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['requested_by_id'], ['users.id'], name=op.f('fk_dispatch_orders_requested_by_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['approved_by_id'], ['users.id'], name=op.f('fk_dispatch_orders_approved_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_dispatch_orders')),
    )
    op.create_index(op.f('ix_dispatch_orders_dispatch_number'), 'dispatch_orders', ['dispatch_number'], unique=True)
    op.create_index(op.f('ix_dispatch_orders_franchise_id'), 'dispatch_orders', ['franchise_id'])
    op.create_index(op.f('ix_dispatch_orders_status'), 'dispatch_orders', ['status'])

    op.create_table(
        'dispatch_order_lines',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('dispatch_order_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('product_name', sa.String(length=300), nullable=False),
        sa.Column('requested_qty', sa.Integer(), nullable=False, server_default=sa.text('0')),
        sa.Column('fulfilled_qty', sa.Integer(), nullable=False, server_default=sa.text('0')),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['dispatch_order_id'], ['dispatch_orders.id'], name=op.f('fk_dispatch_order_lines_dispatch_order_id_dispatch_orders'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_dispatch_order_lines_product_id_products'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_dispatch_order_lines')),
    )
    op.create_index(op.f('ix_dispatch_order_lines_dispatch_order_id'), 'dispatch_order_lines', ['dispatch_order_id'])

    op.create_table(
        'dispatch_media',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('dispatch_order_id', sa.UUID(), nullable=False),
        sa.Column('kind', sa.String(length=20), nullable=False),
        sa.Column('content_type', sa.String(length=60), nullable=False),
        sa.Column('caption', sa.String(length=200), nullable=True),
        sa.Column('data', sa.LargeBinary(), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['dispatch_order_id'], ['dispatch_orders.id'], name=op.f('fk_dispatch_media_dispatch_order_id_dispatch_orders'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['created_by_id'], ['users.id'], name=op.f('fk_dispatch_media_created_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_dispatch_media')),
    )
    op.create_index(op.f('ix_dispatch_media_dispatch_order_id'), 'dispatch_media', ['dispatch_order_id'])

    # Now that dispatch_orders exists, wire the inventory_items → dispatch FK.
    op.create_foreign_key(
        op.f('fk_inventory_items_dispatch_order_id_dispatch_orders'),
        'inventory_items', 'dispatch_orders', ['dispatch_order_id'], ['id'], ondelete='SET NULL',
    )


def downgrade() -> None:
    op.drop_constraint(op.f('fk_inventory_items_dispatch_order_id_dispatch_orders'), 'inventory_items', type_='foreignkey')
    op.drop_index(op.f('ix_dispatch_media_dispatch_order_id'), table_name='dispatch_media')
    op.drop_table('dispatch_media')
    op.drop_index(op.f('ix_dispatch_order_lines_dispatch_order_id'), table_name='dispatch_order_lines')
    op.drop_table('dispatch_order_lines')
    op.drop_index(op.f('ix_dispatch_orders_status'), table_name='dispatch_orders')
    op.drop_index(op.f('ix_dispatch_orders_franchise_id'), table_name='dispatch_orders')
    op.drop_index(op.f('ix_dispatch_orders_dispatch_number'), table_name='dispatch_orders')
    op.drop_table('dispatch_orders')
