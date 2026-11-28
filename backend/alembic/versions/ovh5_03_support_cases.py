"""support_cases table (customer-support tickets, HO → franchise transferable)

Revision ID: ovh5_03_support_cases
Revises: ovh5_02_assign_escalation
Create Date: 2026-09-05 10:20:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = 'ovh5_03_support_cases'
down_revision: Union[str, None] = 'ovh5_02_assign_escalation'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'support_cases',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('case_number', sa.String(length=40), nullable=False),
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=True),
        sa.Column('customer_name', sa.String(length=200), nullable=True),
        sa.Column('customer_phone', sa.String(length=50), nullable=True),
        sa.Column('subject', sa.String(length=300), nullable=False),
        sa.Column('details', sa.Text(), nullable=False),
        sa.Column('ref_order_id', sa.UUID(), nullable=True),
        sa.Column('ref_service_request_id', sa.UUID(), nullable=True),
        sa.Column('status', sa.String(length=20), nullable=False, server_default=sa.text("'open'")),
        sa.Column('assigned_to_id', sa.UUID(), nullable=True),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('resolution_note', sa.Text(), nullable=True),
        sa.Column('data', postgresql.JSONB(), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_support_cases_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_support_cases_customer_id_customers'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['ref_order_id'], ['orders.id'], name=op.f('fk_support_cases_ref_order_id_orders'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['ref_service_request_id'], ['service_requests.id'], name=op.f('fk_support_cases_ref_service_request_id_service_requests'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['assigned_to_id'], ['users.id'], name=op.f('fk_support_cases_assigned_to_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['created_by_id'], ['users.id'], name=op.f('fk_support_cases_created_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_support_cases')),
    )
    op.create_index(op.f('ix_support_cases_case_number'), 'support_cases', ['case_number'], unique=True)
    op.create_index(op.f('ix_support_cases_franchise_id'), 'support_cases', ['franchise_id'])
    op.create_index(op.f('ix_support_cases_customer_id'), 'support_cases', ['customer_id'])
    op.create_index(op.f('ix_support_cases_status'), 'support_cases', ['status'])
    op.create_index(op.f('ix_support_cases_assigned_to_id'), 'support_cases', ['assigned_to_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_support_cases_assigned_to_id'), table_name='support_cases')
    op.drop_index(op.f('ix_support_cases_status'), table_name='support_cases')
    op.drop_index(op.f('ix_support_cases_customer_id'), table_name='support_cases')
    op.drop_index(op.f('ix_support_cases_franchise_id'), table_name='support_cases')
    op.drop_index(op.f('ix_support_cases_case_number'), table_name='support_cases')
    op.drop_table('support_cases')
