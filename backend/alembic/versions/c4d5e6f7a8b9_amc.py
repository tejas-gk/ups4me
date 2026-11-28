"""amc contracts + visits (SOW §9)

Revision ID: c4d5e6f7a8b9
Revises: b3c4d5e6f7a8
Create Date: 2026-07-22 12:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'c4d5e6f7a8b9'
down_revision: Union[str, None] = 'b3c4d5e6f7a8'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'amc_contracts',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('contract_number', sa.String(length=30), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=False),
        sa.Column('warranty_id', sa.UUID(), nullable=True),
        sa.Column('product_name', sa.String(length=200), nullable=True),
        sa.Column('ups4me_serial', sa.String(length=100), nullable=True),
        sa.Column('plan_type', sa.String(length=20), server_default=sa.text("'standard'"), nullable=False),
        sa.Column('status', sa.String(length=20), server_default=sa.text("'active'"), nullable=False),
        sa.Column('months', sa.Integer(), nullable=False),
        sa.Column('start_date', sa.Date(), nullable=False),
        sa.Column('end_date', sa.Date(), nullable=False),
        sa.Column('amount', sa.Numeric(precision=12, scale=2), server_default=sa.text('0'), nullable=False),
        sa.Column('visits_included', sa.Integer(), server_default=sa.text('0'), nullable=False),
        sa.Column('visits_used', sa.Integer(), server_default=sa.text('0'), nullable=False),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('previous_contract_id', sa.UUID(), nullable=True),
        sa.Column('registered_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column(
            'data', postgresql.JSONB(astext_type=sa.Text()),
            server_default=sa.text("'{}'::jsonb"), nullable=False,
        ),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['franchise_id'], ['franchises.id'],
            name=op.f('fk_amc_contracts_franchise_id_franchises'), ondelete='RESTRICT',
        ),
        sa.ForeignKeyConstraint(
            ['customer_id'], ['customers.id'],
            name=op.f('fk_amc_contracts_customer_id_customers'), ondelete='RESTRICT',
        ),
        sa.ForeignKeyConstraint(
            ['warranty_id'], ['warranties.id'],
            name=op.f('fk_amc_contracts_warranty_id_warranties'), ondelete='SET NULL',
        ),
        sa.ForeignKeyConstraint(
            ['previous_contract_id'], ['amc_contracts.id'],
            name=op.f('fk_amc_contracts_previous_contract_id_amc_contracts'), ondelete='SET NULL',
        ),
        sa.ForeignKeyConstraint(
            ['created_by_id'], ['users.id'],
            name=op.f('fk_amc_contracts_created_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_amc_contracts')),
    )
    op.create_index(op.f('ix_amc_contracts_franchise_id'), 'amc_contracts', ['franchise_id'])
    op.create_index(op.f('ix_amc_contracts_contract_number'), 'amc_contracts', ['contract_number'], unique=True)
    op.create_index(op.f('ix_amc_contracts_customer_id'), 'amc_contracts', ['customer_id'])
    op.create_index(op.f('ix_amc_contracts_ups4me_serial'), 'amc_contracts', ['ups4me_serial'])
    op.create_index(op.f('ix_amc_contracts_status'), 'amc_contracts', ['status'])
    op.create_index(op.f('ix_amc_contracts_end_date'), 'amc_contracts', ['end_date'])

    op.create_table(
        'amc_visits',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('amc_contract_id', sa.UUID(), nullable=False),
        sa.Column('visited_on', sa.Date(), nullable=False),
        sa.Column('summary', sa.Text(), nullable=True),
        sa.Column('service_request_id', sa.UUID(), nullable=True),
        sa.Column('technician_id', sa.UUID(), nullable=True),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['amc_contract_id'], ['amc_contracts.id'],
            name=op.f('fk_amc_visits_amc_contract_id_amc_contracts'), ondelete='CASCADE',
        ),
        sa.ForeignKeyConstraint(
            ['service_request_id'], ['service_requests.id'],
            name=op.f('fk_amc_visits_service_request_id_service_requests'), ondelete='SET NULL',
        ),
        sa.ForeignKeyConstraint(
            ['technician_id'], ['users.id'],
            name=op.f('fk_amc_visits_technician_id_users'), ondelete='SET NULL',
        ),
        sa.ForeignKeyConstraint(
            ['created_by_id'], ['users.id'],
            name=op.f('fk_amc_visits_created_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_amc_visits')),
    )
    op.create_index(op.f('ix_amc_visits_amc_contract_id'), 'amc_visits', ['amc_contract_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_amc_visits_amc_contract_id'), table_name='amc_visits')
    op.drop_table('amc_visits')
    op.drop_index(op.f('ix_amc_contracts_end_date'), table_name='amc_contracts')
    op.drop_index(op.f('ix_amc_contracts_status'), table_name='amc_contracts')
    op.drop_index(op.f('ix_amc_contracts_ups4me_serial'), table_name='amc_contracts')
    op.drop_index(op.f('ix_amc_contracts_customer_id'), table_name='amc_contracts')
    op.drop_index(op.f('ix_amc_contracts_contract_number'), table_name='amc_contracts')
    op.drop_index(op.f('ix_amc_contracts_franchise_id'), table_name='amc_contracts')
    op.drop_table('amc_contracts')
