"""quotations.customer_id — quotes raised directly for an existing customer

Revision ID: ovh2_06_quote_customer
Revises: ovh2_05_dispatch_orders
Create Date: 2026-08-19 12:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh2_06_quote_customer'
down_revision: Union[str, None] = 'ovh2_05_dispatch_orders'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('quotations', sa.Column('customer_id', sa.UUID(), nullable=True))
    op.create_foreign_key(
        op.f('fk_quotations_customer_id_customers'),
        'quotations', 'customers', ['customer_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index(op.f('ix_quotations_customer_id'), 'quotations', ['customer_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_quotations_customer_id'), table_name='quotations')
    op.drop_constraint(op.f('fk_quotations_customer_id_customers'), 'quotations', type_='foreignkey')
    op.drop_column('quotations', 'customer_id')
