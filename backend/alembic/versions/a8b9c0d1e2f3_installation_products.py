"""installation jobs link order/invoice + job items (products from invoice)

Revision ID: a8b9c0d1e2f3
Revises: f7a8b9c0d1e2
Create Date: 2026-08-08 10:10:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'a8b9c0d1e2f3'
down_revision: Union[str, None] = 'f7a8b9c0d1e2'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('installation_jobs', sa.Column('order_id', sa.UUID(), nullable=True))
    op.add_column('installation_jobs', sa.Column('invoice_id', sa.UUID(), nullable=True))
    op.create_foreign_key(
        op.f('fk_installation_jobs_order_id_orders'), 'installation_jobs', 'orders',
        ['order_id'], ['id'], ondelete='SET NULL',
    )
    op.create_foreign_key(
        op.f('fk_installation_jobs_invoice_id_invoices'), 'installation_jobs', 'invoices',
        ['invoice_id'], ['id'], ondelete='SET NULL',
    )
    op.create_table(
        'installation_job_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('installation_job_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('description', sa.String(length=300), nullable=True),
        sa.Column('quantity', sa.Integer(), server_default=sa.text('1'), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['installation_job_id'], ['installation_jobs.id'],
            name=op.f('fk_installation_job_items_installation_job_id_installation_jobs'),
            ondelete='CASCADE',
        ),
        sa.ForeignKeyConstraint(
            ['product_id'], ['products.id'],
            name=op.f('fk_installation_job_items_product_id_products'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_installation_job_items')),
    )
    op.create_index(
        op.f('ix_installation_job_items_installation_job_id'),
        'installation_job_items', ['installation_job_id'],
    )


def downgrade() -> None:
    op.drop_index(
        op.f('ix_installation_job_items_installation_job_id'), table_name='installation_job_items'
    )
    op.drop_table('installation_job_items')
    op.drop_constraint(
        op.f('fk_installation_jobs_invoice_id_invoices'), 'installation_jobs', type_='foreignkey'
    )
    op.drop_constraint(
        op.f('fk_installation_jobs_order_id_orders'), 'installation_jobs', type_='foreignkey'
    )
    op.drop_column('installation_jobs', 'invoice_id')
    op.drop_column('installation_jobs', 'order_id')
