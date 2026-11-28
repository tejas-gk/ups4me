"""warranty coverage_type + extended_months (SOW §8)

Revision ID: d5e6f7a8b9c0
Revises: c4d5e6f7a8b9
Create Date: 2026-07-22 15:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'd5e6f7a8b9c0'
down_revision: Union[str, None] = 'c4d5e6f7a8b9'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        'warranties',
        sa.Column('extended_months', sa.Integer(), server_default=sa.text('0'), nullable=False),
    )
    op.add_column(
        'warranties',
        sa.Column('coverage_type', sa.String(length=20), server_default=sa.text("'onsite'"), nullable=False),
    )


def downgrade() -> None:
    op.drop_column('warranties', 'coverage_type')
    op.drop_column('warranties', 'extended_months')
