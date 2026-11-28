"""purchase_orders: nullable franchise_id + source/delivery address; po_media table

Revision ID: ovh2_04_po_obtain
Revises: ovh2_03_inventory_items
Create Date: 2026-08-19 10:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh2_04_po_obtain'
down_revision: Union[str, None] = 'ovh2_03_inventory_items'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.alter_column('purchase_orders', 'franchise_id', existing_type=sa.UUID(), nullable=True)
    op.add_column('purchase_orders', sa.Column('source_address', sa.String(length=500), nullable=True))
    op.add_column('purchase_orders', sa.Column('delivery_address', sa.String(length=500), nullable=True))

    op.create_table(
        'po_media',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('purchase_order_id', sa.UUID(), nullable=False),
        sa.Column('kind', sa.String(length=20), nullable=False),
        sa.Column('content_type', sa.String(length=60), nullable=False),
        sa.Column('caption', sa.String(length=200), nullable=True),
        sa.Column('data', sa.LargeBinary(), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['purchase_order_id'], ['purchase_orders.id'], name=op.f('fk_po_media_purchase_order_id_purchase_orders'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['created_by_id'], ['users.id'], name=op.f('fk_po_media_created_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_po_media')),
    )
    op.create_index(op.f('ix_po_media_purchase_order_id'), 'po_media', ['purchase_order_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_po_media_purchase_order_id'), table_name='po_media')
    op.drop_table('po_media')
    op.drop_column('purchase_orders', 'delivery_address')
    op.drop_column('purchase_orders', 'source_address')
    op.alter_column('purchase_orders', 'franchise_id', existing_type=sa.UUID(), nullable=False)
