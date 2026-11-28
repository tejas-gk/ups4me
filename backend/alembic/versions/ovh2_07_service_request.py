"""service_request_items + service request coverage/charge/contact/override columns

Revision ID: ovh2_07_service_request
Revises: ovh2_06_quote_customer
Create Date: 2026-08-19 12:20:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'ovh2_07_service_request'
down_revision: Union[str, None] = 'ovh2_06_quote_customer'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('service_requests', sa.Column('amc_id', sa.UUID(), nullable=True))
    op.add_column('service_requests', sa.Column('coverage_type', sa.String(length=20), nullable=False, server_default=sa.text("'none'")))
    op.add_column('service_requests', sa.Column('service_address', sa.String(length=500), nullable=True))
    op.add_column('service_requests', sa.Column('contact_name', sa.String(length=200), nullable=True))
    op.add_column('service_requests', sa.Column('contact_phone', sa.String(length=50), nullable=True))
    op.add_column('service_requests', sa.Column('invoice_id', sa.UUID(), nullable=True))
    op.add_column('service_requests', sa.Column('override_amount', sa.Numeric(precision=12, scale=2), nullable=True))
    op.add_column('service_requests', sa.Column('override_status', sa.String(length=20), nullable=False, server_default=sa.text("'none'")))
    op.add_column('service_requests', sa.Column('override_by_id', sa.UUID(), nullable=True))
    op.add_column('service_requests', sa.Column('override_note', sa.Text(), nullable=True))
    op.create_foreign_key(op.f('fk_service_requests_amc_id_amc_contracts'), 'service_requests', 'amc_contracts', ['amc_id'], ['id'], ondelete='SET NULL')
    op.create_foreign_key(op.f('fk_service_requests_invoice_id_invoices'), 'service_requests', 'invoices', ['invoice_id'], ['id'], ondelete='SET NULL')
    op.create_foreign_key(op.f('fk_service_requests_override_by_id_users'), 'service_requests', 'users', ['override_by_id'], ['id'], ondelete='SET NULL')

    op.create_table(
        'service_request_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_request_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('description', sa.String(length=300), nullable=False),
        sa.Column('quantity', sa.Integer(), nullable=False, server_default=sa.text('1')),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_request_id'], ['service_requests.id'], name=op.f('fk_service_request_items_service_request_id_service_requests'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_service_request_items_product_id_products'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_service_request_items')),
    )
    op.create_index(op.f('ix_service_request_items_service_request_id'), 'service_request_items', ['service_request_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_service_request_items_service_request_id'), table_name='service_request_items')
    op.drop_table('service_request_items')
    for c in ('fk_service_requests_override_by_id_users', 'fk_service_requests_invoice_id_invoices', 'fk_service_requests_amc_id_amc_contracts'):
        op.drop_constraint(op.f(c), 'service_requests', type_='foreignkey')
    for col in ('override_note', 'override_by_id', 'override_status', 'override_amount', 'invoice_id', 'contact_phone', 'contact_name', 'service_address', 'coverage_type', 'amc_id'):
        op.drop_column('service_requests', col)
