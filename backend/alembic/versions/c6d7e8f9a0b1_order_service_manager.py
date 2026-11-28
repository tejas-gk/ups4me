"""order hand-off: assigned_service_manager_id

Revision ID: c6d7e8f9a0b1
Revises: b5c6d7e8f9a0
Create Date: 2026-08-18 04:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'c6d7e8f9a0b1'
down_revision: Union[str, None] = 'b5c6d7e8f9a0'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('orders', sa.Column('assigned_service_manager_id', sa.UUID(), nullable=True))
    op.create_index(
        op.f('ix_orders_assigned_service_manager_id'),
        'orders', ['assigned_service_manager_id'],
    )
    op.create_foreign_key(
        op.f('fk_orders_assigned_service_manager_id_users'),
        'orders', 'users', ['assigned_service_manager_id'], ['id'], ondelete='SET NULL',
    )


def downgrade() -> None:
    op.drop_constraint(
        op.f('fk_orders_assigned_service_manager_id_users'), 'orders', type_='foreignkey'
    )
    op.drop_index(op.f('ix_orders_assigned_service_manager_id'), table_name='orders')
    op.drop_column('orders', 'assigned_service_manager_id')
