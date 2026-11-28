"""allow finance users to be optionally scoped to a single franchise

Revision ID: ovh3_04_finance_scope
Revises: ovh3_03_codes_gst_addr
Create Date: 2026-08-31 10:30:00.000000
"""
from typing import Sequence, Union

from alembic import op


revision: str = 'ovh3_04_finance_scope'
down_revision: Union[str, None] = 'ovh3_03_codes_gst_addr'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None

# HO roles that must stay unbound (all HO roles except finance).
_OLD = (
    "(role IN ('admin', 'ho_executive', 'finance', 'warehouse') AND franchise_id IS NULL) "
    "OR (role NOT IN ('admin', 'ho_executive', 'finance', 'warehouse') AND franchise_id IS NOT NULL)"
)
_NEW = (
    "(role = 'finance') "
    "OR (role IN ('admin', 'ho_executive', 'warehouse') AND franchise_id IS NULL) "
    "OR (role NOT IN ('admin', 'ho_executive', 'finance', 'warehouse') AND franchise_id IS NOT NULL)"
)


def upgrade() -> None:
    op.drop_constraint(op.f('ck_users_franchise_scope'), 'users', type_='check')
    op.create_check_constraint('franchise_scope', 'users', _NEW)


def downgrade() -> None:
    op.drop_constraint(op.f('ck_users_franchise_scope'), 'users', type_='check')
    op.create_check_constraint('franchise_scope', 'users', _OLD)
