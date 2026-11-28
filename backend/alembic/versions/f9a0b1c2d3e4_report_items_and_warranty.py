"""installation_report_items + per-product warranties + warranty_extension_requests

Revision ID: f9a0b1c2d3e4
Revises: e8f9a0b1c2d3
Create Date: 2026-08-18 07:20:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'f9a0b1c2d3e4'
down_revision: Union[str, None] = 'e8f9a0b1c2d3'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- installation_report_items ---
    op.create_table(
        'installation_report_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('installation_report_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('description', sa.String(length=300), nullable=True),
        sa.Column('installed', sa.Boolean(), nullable=False, server_default=sa.text('true')),
        sa.Column('installed_qty', sa.Integer(), nullable=False, server_default=sa.text('1')),
        sa.Column('not_installed_reason', sa.String(length=500), nullable=True),
        sa.Column('readings', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['installation_report_id'], ['installation_reports.id'], name=op.f('fk_installation_report_items_installation_report_id_installation_reports'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_installation_report_items_product_id_products'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_installation_report_items')),
    )
    op.create_index(op.f('ix_installation_report_items_installation_report_id'), 'installation_report_items', ['installation_report_id'])

    # --- warranties: per-product (multiple per job) ---
    op.add_column('warranties', sa.Column('product_id', sa.UUID(), nullable=True))
    op.create_foreign_key(op.f('fk_warranties_product_id_products'), 'warranties', 'products', ['product_id'], ['id'], ondelete='SET NULL')
    op.drop_index('ix_warranties_installation_job_id', table_name='warranties')
    op.create_index('ix_warranties_installation_job_id', 'warranties', ['installation_job_id'], unique=False)

    # --- warranty_extension_requests ---
    op.create_table(
        'warranty_extension_requests',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('installation_job_id', sa.UUID(), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=False),
        sa.Column('warranty_ids', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'[]'::jsonb"), nullable=False),
        sa.Column('total_months', sa.Integer(), nullable=False),
        sa.Column('note', sa.String(length=500), nullable=True),
        sa.Column('status', sa.String(length=20), server_default=sa.text("'pending'"), nullable=False),
        sa.Column('amount', sa.Numeric(precision=12, scale=2), nullable=True),
        sa.Column('invoice_id', sa.UUID(), nullable=True),
        sa.Column('requested_by_id', sa.UUID(), nullable=True),
        sa.Column('decided_by_id', sa.UUID(), nullable=True),
        sa.Column('decided_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('decision_note', sa.String(length=500), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_warranty_extension_requests_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['installation_job_id'], ['installation_jobs.id'], name=op.f('fk_warranty_extension_requests_installation_job_id_installation_jobs'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_warranty_extension_requests_customer_id_customers'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['invoice_id'], ['invoices.id'], name=op.f('fk_warranty_extension_requests_invoice_id_invoices'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['requested_by_id'], ['users.id'], name=op.f('fk_warranty_extension_requests_requested_by_id_users'), ondelete='SET NULL'),
        sa.ForeignKeyConstraint(['decided_by_id'], ['users.id'], name=op.f('fk_warranty_extension_requests_decided_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_warranty_extension_requests')),
    )
    op.create_index(op.f('ix_warranty_extension_requests_franchise_id'), 'warranty_extension_requests', ['franchise_id'])
    op.create_index(op.f('ix_warranty_extension_requests_installation_job_id'), 'warranty_extension_requests', ['installation_job_id'])
    op.create_index(op.f('ix_warranty_extension_requests_customer_id'), 'warranty_extension_requests', ['customer_id'])
    op.create_index(op.f('ix_warranty_extension_requests_status'), 'warranty_extension_requests', ['status'])


def downgrade() -> None:
    op.drop_table('warranty_extension_requests')
    op.drop_index('ix_warranties_installation_job_id', table_name='warranties')
    op.create_index('ix_warranties_installation_job_id', 'warranties', ['installation_job_id'], unique=True)
    op.drop_constraint(op.f('fk_warranties_product_id_products'), 'warranties', type_='foreignkey')
    op.drop_column('warranties', 'product_id')
    op.drop_index(op.f('ix_installation_report_items_installation_report_id'), table_name='installation_report_items')
    op.drop_table('installation_report_items')
