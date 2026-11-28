"""franchises.contact_person + users.active_franchise_ids (HO scope selector)

Revision ID: ovh2_01_franchise_scope
Revises: a0b1c2d3e4f5
Create Date: 2026-08-19 09:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'ovh2_01_franchise_scope'
down_revision: Union[str, None] = 'a0b1c2d3e4f5'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        'franchises',
        sa.Column('contact_person', sa.String(length=200), nullable=True),
    )
    op.add_column(
        'users',
        sa.Column(
            'active_franchise_ids',
            postgresql.JSONB(astext_type=sa.Text()),
            server_default=sa.text("'[]'::jsonb"),
            nullable=False,
        ),
    )


def downgrade() -> None:
    op.drop_column('users', 'active_franchise_ids')
    op.drop_column('franchises', 'contact_person')
