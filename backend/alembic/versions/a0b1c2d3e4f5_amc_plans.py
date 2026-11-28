"""amc_plans master + amc_contracts plan/payment/invoice columns

Revision ID: a0b1c2d3e4f5
Revises: f9a0b1c2d3e4
Create Date: 2026-08-18 08:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'a0b1c2d3e4f5'
down_revision: Union[str, None] = 'f9a0b1c2d3e4'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'amc_plans',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('name', sa.String(length=120), nullable=False),
        sa.Column('months', sa.Integer(), nullable=False, server_default=sa.text('12')),
        sa.Column('visits_included', sa.Integer(), nullable=False, server_default=sa.text('0')),
        sa.Column('cost', sa.Numeric(precision=12, scale=2), nullable=False, server_default=sa.text('0')),
        sa.Column('params', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.text('true')),
        sa.Column('sort', sa.Integer(), nullable=False, server_default=sa.text('0')),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_amc_plans')),
    )

    op.add_column('amc_contracts', sa.Column('amc_plan_id', sa.UUID(), nullable=True))
    op.add_column('amc_contracts', sa.Column('payment_completed', sa.Boolean(), nullable=False, server_default=sa.text('false')))
    op.add_column('amc_contracts', sa.Column('invoice_id', sa.UUID(), nullable=True))
    op.create_foreign_key(op.f('fk_amc_contracts_amc_plan_id_amc_plans'), 'amc_contracts', 'amc_plans', ['amc_plan_id'], ['id'], ondelete='SET NULL')
    op.create_foreign_key(op.f('fk_amc_contracts_invoice_id_invoices'), 'amc_contracts', 'invoices', ['invoice_id'], ['id'], ondelete='SET NULL')


def downgrade() -> None:
    op.drop_constraint(op.f('fk_amc_contracts_invoice_id_invoices'), 'amc_contracts', type_='foreignkey')
    op.drop_constraint(op.f('fk_amc_contracts_amc_plan_id_amc_plans'), 'amc_contracts', type_='foreignkey')
    op.drop_column('amc_contracts', 'invoice_id')
    op.drop_column('amc_contracts', 'payment_completed')
    op.drop_column('amc_contracts', 'amc_plan_id')
    op.drop_table('amc_plans')
