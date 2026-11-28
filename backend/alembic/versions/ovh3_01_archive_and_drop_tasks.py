"""archive support (products, vendors) + drop the removed tasks feature

Revision ID: ovh3_01_archive_drop_tasks
Revises: ovh2_09_spare_parts
Create Date: 2026-08-30 12:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh3_01_archive_drop_tasks'
down_revision: Union[str, None] = 'ovh2_09_spare_parts'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Archive support: a nullable timestamp (NULL = live, set = archived).
    op.add_column('products', sa.Column('archived_at', sa.DateTime(timezone=True), nullable=True))
    op.add_column('vendors', sa.Column('archived_at', sa.DateTime(timezone=True), nullable=True))

    # The Tasks feature was removed platform-wide. Nothing references `tasks`
    # (no inbound FKs), so the table drops cleanly (indexes drop with it).
    op.drop_table('tasks')


def downgrade() -> None:
    op.drop_column('vendors', 'archived_at')
    op.drop_column('products', 'archived_at')
    # Note: the `tasks` table is not recreated on downgrade (feature retired).
