"""make user franchise binding optional for every role

Revision ID: ovh6_05_optional_user_franchise
Revises: ovh6_04_franchise_type
"""

from collections.abc import Sequence

from alembic import op

revision: str = "ovh6_05_optional_user_franchise"
down_revision: str | None = "ovh6_04_franchise_type"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


_PREVIOUS_CHECK = (
    "(role IN ('finance', 'customer_support')) "
    "OR (role IN ('admin', 'ho_executive', 'warehouse_manager', 'warehouse_executive') "
    "AND franchise_id IS NULL) "
    "OR (role NOT IN ('admin', 'ho_executive', 'finance', 'warehouse_manager', "
    "'warehouse_executive', 'customer_support') AND franchise_id IS NOT NULL)"
)


def upgrade() -> None:
    op.drop_constraint(op.f("ck_users_franchise_scope"), "users", type_="check")


def downgrade() -> None:
    op.create_check_constraint("franchise_scope", "users", _PREVIOUS_CHECK)
