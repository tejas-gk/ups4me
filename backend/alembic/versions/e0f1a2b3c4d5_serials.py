"""serials

Revision ID: e0f1a2b3c4d5
Revises: d9e0f1a2b3c4
Create Date: 2026-07-14 23:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'e0f1a2b3c4d5'
down_revision: Union[str, None] = 'd9e0f1a2b3c4'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('products', sa.Column('is_own_brand', sa.Boolean(), server_default=sa.text('true'), nullable=False))
    op.add_column('products', sa.Column('brand', sa.String(length=120), nullable=True))
    op.add_column('installation_reports', sa.Column('product_id', sa.UUID(), nullable=True))
    op.create_foreign_key(
        op.f('fk_installation_reports_product_id_products'),
        'installation_reports', 'products', ['product_id'], ['id'], ondelete='SET NULL',
    )


def downgrade() -> None:
    op.drop_constraint(op.f('fk_installation_reports_product_id_products'), 'installation_reports', type_='foreignkey')
    op.drop_column('installation_reports', 'product_id')
    op.drop_column('products', 'brand')
    op.drop_column('products', 'is_own_brand')
