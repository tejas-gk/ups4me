"""service_requests

Revision ID: a6b7c8d9e0f1
Revises: f5a6b7c8d9e0
Create Date: 2026-07-14 17:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'a6b7c8d9e0f1'
down_revision: Union[str, None] = 'f5a6b7c8d9e0'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'service_requests',
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('service_number', sa.String(length=40), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('order_id', sa.UUID(), nullable=True),
        sa.Column('warranty_id', sa.UUID(), nullable=True),
        sa.Column('serial_number', sa.String(length=100), nullable=True),
        sa.Column('service_type', sa.String(length=30), nullable=False),
        sa.Column('service_category', sa.String(length=100), nullable=True),
        sa.Column('request_source', sa.String(length=20), nullable=False),
        sa.Column('priority', sa.String(length=10), nullable=False),
        sa.Column('complaint', sa.Text(), nullable=True),
        sa.Column('warranty_status', sa.String(length=30), nullable=True),
        sa.Column('amc_status', sa.String(length=30), nullable=True),
        sa.Column('technician_id', sa.UUID(), nullable=True),
        sa.Column('assigned_by_id', sa.UUID(), nullable=True),
        sa.Column('assigned_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('scheduled_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('technician_notes', sa.Text(), nullable=True),
        sa.Column('inspection_report', sa.Text(), nullable=True),
        sa.Column('estimate_amount', sa.Numeric(precision=12, scale=2), nullable=True),
        sa.Column('customer_approved', sa.Boolean(), nullable=True),
        sa.Column('work_performed', sa.Text(), nullable=True),
        sa.Column('service_charge', sa.Numeric(precision=12, scale=2), nullable=True),
        sa.Column('parts_cost', sa.Numeric(precision=12, scale=2), nullable=True),
        sa.Column('invoice_number', sa.String(length=100), nullable=True),
        sa.Column('payment_status', sa.String(length=20), nullable=True),
        sa.Column('rating', sa.Integer(), nullable=True),
        sa.Column('customer_comments', sa.Text(), nullable=True),
        sa.Column('resolution', sa.String(length=30), nullable=True),
        sa.Column('status', sa.String(length=30), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('data', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_service_requests_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_service_requests_customer_id_customers'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_service_requests_product_id_products'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['order_id'], ['orders.id'], name=op.f('fk_service_requests_order_id_orders'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['warranty_id'], ['warranties.id'], name=op.f('fk_service_requests_warranty_id_warranties'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['technician_id'], ['users.id'], name=op.f('fk_service_requests_technician_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['assigned_by_id'], ['users.id'], name=op.f('fk_service_requests_assigned_by_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['created_by_id'], ['users.id'], name=op.f('fk_service_requests_created_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_service_requests')),
    )
    op.create_index(op.f('ix_service_requests_franchise_id'), 'service_requests', ['franchise_id'], unique=False)
    op.create_index(op.f('ix_service_requests_service_number'), 'service_requests', ['service_number'], unique=True)
    op.create_index(op.f('ix_service_requests_customer_id'), 'service_requests', ['customer_id'], unique=False)
    op.create_index(op.f('ix_service_requests_technician_id'), 'service_requests', ['technician_id'], unique=False)
    op.create_index(op.f('ix_service_requests_priority'), 'service_requests', ['priority'], unique=False)
    op.create_index(op.f('ix_service_requests_status'), 'service_requests', ['status'], unique=False)


def downgrade() -> None:
    op.drop_table('service_requests')
