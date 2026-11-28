"""backfill amc_contracts.amc_plan_id from admin AMC plans (unambiguous match)

Revision ID: ovh3_02_amc_backfill
Revises: ovh3_01_archive_drop_tasks
Create Date: 2026-08-30 14:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh3_02_amc_backfill'
down_revision: Union[str, None] = 'ovh3_01_archive_drop_tasks'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Link legacy contracts (amc_plan_id NULL) to an admin plan ONLY when exactly
    # one active plan matches on (months, visits_included). Ambiguous/no-match
    # contracts are left NULL (they display as their stored months/visits).
    op.execute(
        sa.text(
            """
            UPDATE amc_contracts c
            SET amc_plan_id = p.id
            FROM amc_plans p
            WHERE c.amc_plan_id IS NULL
              AND p.is_active = true
              AND p.months = c.months
              AND p.visits_included = c.visits_included
              AND (
                SELECT count(*) FROM amc_plans p2
                WHERE p2.is_active = true
                  AND p2.months = c.months
                  AND p2.visits_included = c.visits_included
              ) = 1
            """
        )
    )


def downgrade() -> None:
    # Data backfill only — not reversible.
    pass
