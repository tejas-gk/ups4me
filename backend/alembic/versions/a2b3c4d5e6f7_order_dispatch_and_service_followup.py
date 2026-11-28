"""order dispatch/delivery coordination + service follow-up date

Revision ID: a2b3c4d5e6f7
Revises: f1a2b3c4d5e6
Create Date: 2026-07-22 10:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'a2b3c4d5e6f7'
down_revision: Union[str, None] = 'f1a2b3c4d5e6'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # #20 Packing & dispatch coordination (SOW §6.1)
    op.add_column(
        'orders',
        sa.Column(
            'packing_status', sa.String(length=20),
            server_default=sa.text("'not_started'"), nullable=False,
        ),
    )
    op.add_column('orders', sa.Column('transport_name', sa.String(length=120), nullable=True))
    op.add_column('orders', sa.Column('tracking_no', sa.String(length=120), nullable=True))
    op.add_column('orders', sa.Column('dispatched_on', sa.Date(), nullable=True))
    op.add_column('orders', sa.Column('expected_delivery_on', sa.Date(), nullable=True))
    # #20 Delivery confirmation (SOW §6.2)
    op.add_column('orders', sa.Column('received_by', sa.String(length=200), nullable=True))
    op.add_column('orders', sa.Column('damage_shortage_report', sa.Text(), nullable=True))
    op.add_column('orders', sa.Column('customer_remarks', sa.String(length=1000), nullable=True))

    # #58 Scheduled service/complaint follow-up date
    op.add_column('service_requests', sa.Column('next_follow_up', sa.Date(), nullable=True))


def downgrade() -> None:
    op.drop_column('service_requests', 'next_follow_up')
    op.drop_column('orders', 'customer_remarks')
    op.drop_column('orders', 'damage_shortage_report')
    op.drop_column('orders', 'received_by')
    op.drop_column('orders', 'expected_delivery_on')
    op.drop_column('orders', 'dispatched_on')
    op.drop_column('orders', 'tracking_no')
    op.drop_column('orders', 'transport_name')
    op.drop_column('orders', 'packing_status')
