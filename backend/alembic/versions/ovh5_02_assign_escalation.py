"""assignment columns (logistics/warehouse/franchise executives) + order escalation

Revision ID: ovh5_02_assign_escalation
Revises: ovh5_01_role_rename_and_scope
Create Date: 2026-09-05 10:10:00.000000

All additive + nullable (escalated defaults false) → safe against existing rows.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = 'ovh5_02_assign_escalation'
down_revision: Union[str, None] = 'ovh5_01_role_rename_and_scope'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

_UUID = postgresql.UUID(as_uuid=True)


def upgrade() -> None:
    # --- orders: logistics-executive assignee + escalation ---
    op.add_column('orders', sa.Column('assigned_logistics_executive_id', _UUID, nullable=True))
    op.create_foreign_key(
        'fk_orders_assigned_logistics_executive_id_users', 'orders', 'users',
        ['assigned_logistics_executive_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index(
        'ix_orders_assigned_logistics_executive_id', 'orders',
        ['assigned_logistics_executive_id'],
    )
    op.add_column(
        'orders',
        sa.Column('escalated', sa.Boolean(), server_default=sa.text('false'), nullable=False),
    )
    op.add_column('orders', sa.Column('escalated_at', sa.DateTime(timezone=True), nullable=True))
    op.add_column('orders', sa.Column('escalation_note', sa.String(length=1000), nullable=True))
    op.add_column('orders', sa.Column('escalated_by_id', _UUID, nullable=True))
    op.create_foreign_key(
        'fk_orders_escalated_by_id_users', 'orders', 'users',
        ['escalated_by_id'], ['id'], ondelete='SET NULL',
    )

    # --- dispatch_orders: warehouse-side (dispatch) + franchise-side (receive) execs ---
    op.add_column('dispatch_orders', sa.Column('assigned_executive_id', _UUID, nullable=True))
    op.create_foreign_key(
        'fk_dispatch_orders_assigned_executive_id_users', 'dispatch_orders', 'users',
        ['assigned_executive_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index(
        'ix_dispatch_orders_assigned_executive_id', 'dispatch_orders', ['assigned_executive_id'],
    )
    op.add_column('dispatch_orders', sa.Column('receive_executive_id', _UUID, nullable=True))
    op.create_foreign_key(
        'fk_dispatch_orders_receive_executive_id_users', 'dispatch_orders', 'users',
        ['receive_executive_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index(
        'ix_dispatch_orders_receive_executive_id', 'dispatch_orders', ['receive_executive_id'],
    )

    # --- purchase_orders: warehouse executive assignee (obtain) ---
    op.add_column('purchase_orders', sa.Column('assigned_executive_id', _UUID, nullable=True))
    op.create_foreign_key(
        'fk_purchase_orders_assigned_executive_id_users', 'purchase_orders', 'users',
        ['assigned_executive_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index(
        'ix_purchase_orders_assigned_executive_id', 'purchase_orders', ['assigned_executive_id'],
    )


def downgrade() -> None:
    op.drop_index('ix_purchase_orders_assigned_executive_id', table_name='purchase_orders')
    op.drop_constraint(
        'fk_purchase_orders_assigned_executive_id_users', 'purchase_orders', type_='foreignkey'
    )
    op.drop_column('purchase_orders', 'assigned_executive_id')

    op.drop_index('ix_dispatch_orders_receive_executive_id', table_name='dispatch_orders')
    op.drop_constraint(
        'fk_dispatch_orders_receive_executive_id_users', 'dispatch_orders', type_='foreignkey'
    )
    op.drop_column('dispatch_orders', 'receive_executive_id')
    op.drop_index('ix_dispatch_orders_assigned_executive_id', table_name='dispatch_orders')
    op.drop_constraint(
        'fk_dispatch_orders_assigned_executive_id_users', 'dispatch_orders', type_='foreignkey'
    )
    op.drop_column('dispatch_orders', 'assigned_executive_id')

    op.drop_constraint('fk_orders_escalated_by_id_users', 'orders', type_='foreignkey')
    op.drop_column('orders', 'escalated_by_id')
    op.drop_column('orders', 'escalation_note')
    op.drop_column('orders', 'escalated_at')
    op.drop_column('orders', 'escalated')
    op.drop_index('ix_orders_assigned_logistics_executive_id', table_name='orders')
    op.drop_constraint(
        'fk_orders_assigned_logistics_executive_id_users', 'orders', type_='foreignkey'
    )
    op.drop_column('orders', 'assigned_logistics_executive_id')
