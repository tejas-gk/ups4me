"""UAT round 1: lead address/pincode/email, PO expected delivery + partial
receiving, product warranty coverage (onsite/offsite)

Revision ID: ovh6_01_uat_round1
Revises: ovh5_04_warranty_ext_customer
Create Date: 2026-10-07 12:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'ovh6_01_uat_round1'
down_revision: Union[str, None] = 'ovh5_04_warranty_ext_customer'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('leads', sa.Column('address', sa.String(length=500), nullable=True))
    op.add_column('leads', sa.Column('pincode', sa.String(length=10), nullable=True))
    op.add_column('leads', sa.Column('email', sa.String(length=255), nullable=True))
    op.add_column('purchase_orders', sa.Column('expected_delivery_on', sa.Date(), nullable=True))
    op.add_column(
        'purchase_order_lines',
        sa.Column('received_qty', sa.Integer(), server_default='0', nullable=False),
    )
    # Already-received POs: every line was inwarded in full.
    op.execute(
        "UPDATE purchase_order_lines l SET received_qty = l.quantity "
        "FROM purchase_orders p WHERE p.id = l.purchase_order_id AND p.status = 'received'"
    )
    op.add_column(
        'products',
        sa.Column('warranty_coverage', sa.String(length=10), server_default='onsite', nullable=False),
    )


def downgrade() -> None:
    op.drop_column('products', 'warranty_coverage')
    op.drop_column('purchase_order_lines', 'received_qty')
    op.drop_column('purchase_orders', 'expected_delivery_on')
    op.drop_column('leads', 'email')
    op.drop_column('leads', 'pincode')
    op.drop_column('leads', 'address')
