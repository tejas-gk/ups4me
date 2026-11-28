"""product ledger fields (vendor warranty + dynamic values) + warranty vendor fields

Revision ID: ovh2_02_product_ledger
Revises: ovh2_01_franchise_scope
Create Date: 2026-08-19 09:20:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'ovh2_02_product_ledger'
down_revision: Union[str, None] = 'ovh2_01_franchise_scope'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('products', sa.Column('vendor_warranty_months', sa.Integer(), nullable=True))
    op.add_column(
        'products',
        sa.Column(
            'values',
            postgresql.JSONB(astext_type=sa.Text()),
            server_default=sa.text("'{}'::jsonb"),
            nullable=False,
        ),
    )
    op.add_column('warranties', sa.Column('vendor_serial', sa.String(length=100), nullable=True))
    op.add_column('warranties', sa.Column('vendor_warranty_months', sa.Integer(), nullable=True))


def downgrade() -> None:
    op.drop_column('warranties', 'vendor_warranty_months')
    op.drop_column('warranties', 'vendor_serial')
    op.drop_column('products', 'values')
    op.drop_column('products', 'vendor_warranty_months')
