"""spare parts: product discounts, inventory service link, requests + returns + media

Revision ID: ovh2_09_spare_parts
Revises: ovh2_08_service_report
Create Date: 2026-08-19 13:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh2_09_spare_parts'
down_revision: Union[str, None] = 'ovh2_08_service_report'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('products', sa.Column('warranty_discount_percent', sa.Numeric(precision=5, scale=2), nullable=True))
    op.add_column('products', sa.Column('amc_discount_percent', sa.Numeric(precision=5, scale=2), nullable=True))

    op.add_column('inventory_items', sa.Column('service_request_id', sa.UUID(), nullable=True))
    op.create_foreign_key(op.f('fk_inventory_items_service_request_id_service_requests'), 'inventory_items', 'service_requests', ['service_request_id'], ['id'], ondelete='SET NULL')
    op.create_index(op.f('ix_inventory_items_service_request_id'), 'inventory_items', ['service_request_id'])

    op.create_table(
        'spare_part_requests',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_request_id', sa.UUID(), nullable=False),
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False, server_default=sa.text("'pending'")),
        sa.Column('note', sa.Text(), nullable=True),
        sa.Column('requested_by_id', sa.UUID(), nullable=True),
        sa.Column('decided_by_id', sa.UUID(), nullable=True),
        sa.Column('decided_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('decision_note', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_request_id'], ['service_requests.id'], name=op.f('fk_spare_part_requests_service_request_id_service_requests'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_spare_part_requests_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['requested_by_id'], ['users.id'], name=op.f('fk_spare_part_requests_requested_by_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['decided_by_id'], ['users.id'], name=op.f('fk_spare_part_requests_decided_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_spare_part_requests')),
    )
    op.create_index(op.f('ix_spare_part_requests_service_request_id'), 'spare_part_requests', ['service_request_id'])
    op.create_index(op.f('ix_spare_part_requests_franchise_id'), 'spare_part_requests', ['franchise_id'])
    op.create_index(op.f('ix_spare_part_requests_status'), 'spare_part_requests', ['status'])

    op.create_table(
        'spare_part_request_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('spare_part_request_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('product_name', sa.String(length=300), nullable=False),
        sa.Column('quantity', sa.Integer(), nullable=False, server_default=sa.text('1')),
        sa.Column('unit_price', sa.Numeric(precision=12, scale=2), nullable=False, server_default=sa.text('0')),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['spare_part_request_id'], ['spare_part_requests.id'], name=op.f('fk_spare_part_request_items_spare_part_request_id_spare_part_requests'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_spare_part_request_items_product_id_products'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_spare_part_request_items')),
    )
    op.create_index(op.f('ix_spare_part_request_items_spare_part_request_id'), 'spare_part_request_items', ['spare_part_request_id'])

    op.create_table(
        'spare_part_returns',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_request_id', sa.UUID(), nullable=True),
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('name', sa.String(length=300), nullable=False),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('serial', sa.String(length=100), nullable=True),
        sa.Column('fault', sa.Text(), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False, server_default=sa.text("'pending'")),
        sa.Column('requested_by_id', sa.UUID(), nullable=True),
        sa.Column('decided_by_id', sa.UUID(), nullable=True),
        sa.Column('inventory_item_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_request_id'], ['service_requests.id'], name=op.f('fk_spare_part_returns_service_request_id_service_requests'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_spare_part_returns_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_spare_part_returns_product_id_products'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['inventory_item_id'], ['inventory_items.id'], name=op.f('fk_spare_part_returns_inventory_item_id_inventory_items'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_spare_part_returns')),
    )
    op.create_index(op.f('ix_spare_part_returns_service_request_id'), 'spare_part_returns', ['service_request_id'])
    op.create_index(op.f('ix_spare_part_returns_franchise_id'), 'spare_part_returns', ['franchise_id'])
    op.create_index(op.f('ix_spare_part_returns_status'), 'spare_part_returns', ['status'])

    op.create_table(
        'spare_part_return_media',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('spare_part_return_id', sa.UUID(), nullable=False),
        sa.Column('kind', sa.String(length=20), nullable=False),
        sa.Column('content_type', sa.String(length=60), nullable=False),
        sa.Column('caption', sa.String(length=200), nullable=True),
        sa.Column('data', sa.LargeBinary(), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['spare_part_return_id'], ['spare_part_returns.id'], name=op.f('fk_spare_part_return_media_spare_part_return_id_spare_part_returns'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['created_by_id'], ['users.id'], name=op.f('fk_spare_part_return_media_created_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_spare_part_return_media')),
    )
    op.create_index(op.f('ix_spare_part_return_media_spare_part_return_id'), 'spare_part_return_media', ['spare_part_return_id'])


def downgrade() -> None:
    op.drop_table('spare_part_return_media')
    op.drop_table('spare_part_returns')
    op.drop_table('spare_part_request_items')
    op.drop_table('spare_part_requests')
    op.drop_index(op.f('ix_inventory_items_service_request_id'), table_name='inventory_items')
    op.drop_constraint(op.f('fk_inventory_items_service_request_id_service_requests'), 'inventory_items', type_='foreignkey')
    op.drop_column('inventory_items', 'service_request_id')
    op.drop_column('products', 'amc_discount_percent')
    op.drop_column('products', 'warranty_discount_percent')
