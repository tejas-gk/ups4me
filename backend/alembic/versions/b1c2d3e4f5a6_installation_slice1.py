"""installation slice1: customers + installation_jobs

Revision ID: b1c2d3e4f5a6
Revises: 3f85680e7f88
Create Date: 2026-07-12 20:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'b1c2d3e4f5a6'
down_revision: Union[str, None] = '3f85680e7f88'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'customers',
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('name', sa.String(length=200), nullable=False),
        sa.Column('phone', sa.String(length=50), nullable=True),
        sa.Column('email', sa.String(length=255), nullable=True),
        sa.Column('site_address', sa.String(length=500), nullable=True),
        sa.Column('billing_address', sa.String(length=500), nullable=True),
        sa.Column('notes', sa.String(length=1000), nullable=True),
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_customers_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_customers')),
    )
    op.create_index(op.f('ix_customers_franchise_id'), 'customers', ['franchise_id'], unique=False)

    op.create_table(
        'installation_jobs',
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=False),
        sa.Column('technician_id', sa.UUID(), nullable=True),
        sa.Column('status', sa.String(length=30), nullable=False),
        sa.Column('invoice_number', sa.String(length=100), nullable=True),
        sa.Column('product_name', sa.String(length=200), nullable=True),
        sa.Column('site_address', sa.String(length=500), nullable=True),
        sa.Column('slot_start', sa.DateTime(timezone=True), nullable=True),
        sa.Column('slot_end', sa.DateTime(timezone=True), nullable=True),
        sa.Column('assigned_by_id', sa.UUID(), nullable=True),
        sa.Column('assigned_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('data', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_installation_jobs_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_installation_jobs_customer_id_customers'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['technician_id'], ['users.id'], name=op.f('fk_installation_jobs_technician_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['assigned_by_id'], ['users.id'], name=op.f('fk_installation_jobs_assigned_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_installation_jobs')),
    )
    op.create_index(op.f('ix_installation_jobs_franchise_id'), 'installation_jobs', ['franchise_id'], unique=False)
    op.create_index(op.f('ix_installation_jobs_customer_id'), 'installation_jobs', ['customer_id'], unique=False)
    op.create_index(op.f('ix_installation_jobs_technician_id'), 'installation_jobs', ['technician_id'], unique=False)
    op.create_index(op.f('ix_installation_jobs_status'), 'installation_jobs', ['status'], unique=False)


def downgrade() -> None:
    op.drop_table('installation_jobs')
    op.drop_table('customers')
