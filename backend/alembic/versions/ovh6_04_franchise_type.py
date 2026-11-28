"""franchise type: franchise (default) or brand shop

Revision ID: ovh6_04_franchise_type
Revises: ovh6_03_unit_media
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "ovh6_04_franchise_type"
down_revision: str | None = "ovh6_03_unit_media"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "franchises",
        sa.Column(
            "type",
            sa.String(length=20),
            nullable=False,
            server_default="franchise",
        ),
    )


def downgrade() -> None:
    op.drop_column("franchises", "type")
