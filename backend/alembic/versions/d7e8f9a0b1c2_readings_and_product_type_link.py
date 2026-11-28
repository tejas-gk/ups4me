"""product_type_fields.group + products.product_type_id (readings + type link)

Revision ID: d7e8f9a0b1c2
Revises: c6d7e8f9a0b1
Create Date: 2026-08-18 06:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'd7e8f9a0b1c2'
down_revision: Union[str, None] = 'c6d7e8f9a0b1'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        'product_type_fields',
        sa.Column('group', sa.String(length=20), server_default=sa.text("'requirement'"), nullable=False),
    )
    op.add_column('products', sa.Column('product_type_id', sa.UUID(), nullable=True))
    op.create_foreign_key(
        op.f('fk_products_product_type_id_product_types'),
        'products', 'product_types', ['product_type_id'], ['id'], ondelete='SET NULL',
    )


def downgrade() -> None:
    op.drop_constraint(
        op.f('fk_products_product_type_id_product_types'), 'products', type_='foreignkey'
    )
    op.drop_column('products', 'product_type_id')
    op.drop_column('product_type_fields', 'group')
