"""audit index + order owner_id + payment_status remap (unpaid/credit/paid)

Revision ID: ovh3_06_audit_owner_payment
Revises: ovh3_05_notif_scope
Create Date: 2026-09-01 12:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'ovh3_06_audit_owner_payment'
down_revision: Union[str, None] = 'ovh3_05_notif_scope'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- Order owner (the handler who converted/created it; goes read-only after
    # the order is transferred to a service manager). New records only. ---
    op.add_column(
        'orders',
        sa.Column('owner_id', sa.dialects.postgresql.UUID(as_uuid=True), nullable=True),
    )
    op.create_foreign_key(
        'fk_orders_owner_id_users', 'orders', 'users',
        ['owner_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index('ix_orders_owner_id', 'orders', ['owner_id'])

    # --- Audit log: fast per-entity timeline lookups (resource_type, resource_id). ---
    op.create_index(
        'ix_audit_logs_resource', 'audit_logs',
        ['resource_type', 'resource_id', 'created_at'],
    )

    # --- Payment status remap: pending/partial → unpaid; paid stays. The new set is
    # {unpaid, credit, paid}. 'paid' is auto-only (set when fully paid). ---
    op.execute("UPDATE orders SET payment_status = 'unpaid' WHERE payment_status IN ('pending', 'partial')")


def downgrade() -> None:
    op.execute("UPDATE orders SET payment_status = 'pending' WHERE payment_status IN ('unpaid', 'credit')")
    op.drop_index('ix_audit_logs_resource', table_name='audit_logs')
    op.drop_index('ix_orders_owner_id', table_name='orders')
    op.drop_constraint('fk_orders_owner_id_users', 'orders', type_='foreignkey')
    op.drop_column('orders', 'owner_id')
