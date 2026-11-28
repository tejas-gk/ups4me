"""amc contracts link a catalog product

Revision ID: b9c0d1e2f3a4
Revises: a8b9c0d1e2f3
Create Date: 2026-08-08 10:20:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'b9c0d1e2f3a4'
down_revision: Union[str, None] = 'a8b9c0d1e2f3'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('amc_contracts', sa.Column('product_id', sa.UUID(), nullable=True))
    op.create_foreign_key(
        op.f('fk_amc_contracts_product_id_products'), 'amc_contracts', 'products',
        ['product_id'], ['id'], ondelete='SET NULL',
    )


def downgrade() -> None:
    op.drop_constraint(
        op.f('fk_amc_contracts_product_id_products'), 'amc_contracts', type_='foreignkey'
    )
    op.drop_column('amc_contracts', 'product_id')
