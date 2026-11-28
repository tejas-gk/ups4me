"""notification_events.scope (internal vs consumer)

Revision ID: ovh3_05_notif_scope
Revises: ovh3_04_finance_scope
Create Date: 2026-09-01 10:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'ovh3_05_notif_scope'
down_revision: Union[str, None] = 'ovh3_04_finance_scope'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        'notification_events',
        sa.Column('scope', sa.String(length=20), server_default='internal', nullable=False),
    )


def downgrade() -> None:
    op.drop_column('notification_events', 'scope')
