"""expire public document links

Revision ID: ovh6_06_document_link_expiry
Revises: ovh6_05_optional_user_franchise
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "ovh6_06_document_link_expiry"
down_revision: str | None = "ovh6_05_optional_user_franchise"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column(
        "document_tokens",
        sa.Column(
            "expires_at",
            sa.DateTime(timezone=True),
            nullable=False,
            server_default=sa.text("now() + interval '7 days'"),
        ),
    )


def downgrade() -> None:
    op.drop_column("document_tokens", "expires_at")
