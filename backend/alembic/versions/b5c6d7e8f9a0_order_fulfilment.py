"""order fulfilment: payments ledger, delivery config, delivery media

Revision ID: b5c6d7e8f9a0
Revises: a4b5c6d7e8f9
Create Date: 2026-08-17 20:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'b5c6d7e8f9a0'
down_revision: Union[str, None] = 'a4b5c6d7e8f9'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- orders: payment total + delivery configuration ---
    op.add_column(
        'orders',
        sa.Column('amount_paid', sa.Numeric(precision=14, scale=2),
                  server_default=sa.text('0'), nullable=False),
    )
    op.add_column('orders', sa.Column('delivery_type', sa.String(length=30), nullable=True))
    op.add_column('orders', sa.Column('courier_name', sa.String(length=120), nullable=True))
    op.add_column('orders', sa.Column('transporter_name', sa.String(length=120), nullable=True))
    op.add_column('orders', sa.Column('transport_number', sa.String(length=120), nullable=True))
    op.add_column('orders', sa.Column('shipping_address', sa.Text(), nullable=True))

    # --- order_payments ledger ---
    op.create_table(
        'order_payments',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('order_id', sa.UUID(), nullable=False),
        sa.Column('paid_on', sa.Date(), nullable=False),
        sa.Column('payment_type', sa.String(length=20), nullable=False),
        sa.Column('amount', sa.Numeric(precision=14, scale=2), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['order_id'], ['orders.id'],
            name=op.f('fk_order_payments_order_id_orders'), ondelete='CASCADE',
        ),
        sa.ForeignKeyConstraint(
            ['created_by_id'], ['users.id'],
            name=op.f('fk_order_payments_created_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_order_payments')),
    )
    op.create_index(op.f('ix_order_payments_order_id'), 'order_payments', ['order_id'])

    # --- order_media (BYTEA cargo/POD photos + acknowledger signature) ---
    op.create_table(
        'order_media',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('order_id', sa.UUID(), nullable=False),
        sa.Column('kind', sa.String(length=20), nullable=False),
        sa.Column('content_type', sa.String(length=60), nullable=False),
        sa.Column('caption', sa.String(length=200), nullable=True),
        sa.Column('data', sa.LargeBinary(), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['order_id'], ['orders.id'],
            name=op.f('fk_order_media_order_id_orders'), ondelete='CASCADE',
        ),
        sa.ForeignKeyConstraint(
            ['created_by_id'], ['users.id'],
            name=op.f('fk_order_media_created_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_order_media')),
    )
    op.create_index(op.f('ix_order_media_order_id'), 'order_media', ['order_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_order_media_order_id'), table_name='order_media')
    op.drop_table('order_media')
    op.drop_index(op.f('ix_order_payments_order_id'), table_name='order_payments')
    op.drop_table('order_payments')
    op.drop_column('orders', 'shipping_address')
    op.drop_column('orders', 'transport_number')
    op.drop_column('orders', 'transporter_name')
    op.drop_column('orders', 'courier_name')
    op.drop_column('orders', 'delivery_type')
    op.drop_column('orders', 'amount_paid')
