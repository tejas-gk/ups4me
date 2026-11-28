"""generalize warranty extension requests: customer-scoped selling (nullable job +
per-line lines + proposed_amount), sellable by customer support / sales

Revision ID: ovh5_04_warranty_ext_customer
Revises: ovh5_03_support_cases
Create Date: 2026-09-05 10:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = 'ovh5_04_warranty_ext_customer'
down_revision: Union[str, None] = 'ovh5_03_support_cases'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.alter_column('warranty_extension_requests', 'installation_job_id', nullable=True)
    op.alter_column('warranty_extension_requests', 'total_months', nullable=True)
    op.add_column(
        'warranty_extension_requests',
        sa.Column('lines', postgresql.JSONB(), server_default=sa.text("'[]'::jsonb"), nullable=False),
    )
    op.add_column(
        'warranty_extension_requests',
        sa.Column('proposed_amount', sa.Numeric(precision=12, scale=2), nullable=True),
    )


def downgrade() -> None:
    op.drop_column('warranty_extension_requests', 'proposed_amount')
    op.drop_column('warranty_extension_requests', 'lines')
    # Restore NOT NULL (existing rows all have values; customer-path rows must be gone).
    op.alter_column('warranty_extension_requests', 'total_months', nullable=False)
    op.alter_column('warranty_extension_requests', 'installation_job_id', nullable=False)
