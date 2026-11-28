"""gst_fields

Revision ID: c8d9e0f1a2b3
Revises: b7c8d9e0f1a2
Create Date: 2026-07-14 20:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'c8d9e0f1a2b3'
down_revision: Union[str, None] = 'b7c8d9e0f1a2'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Seller GST identity
    op.add_column('franchises', sa.Column('gstin', sa.String(length=20), nullable=True))
    op.add_column('franchises', sa.Column('state', sa.String(length=100), nullable=True))
    op.add_column('franchises', sa.Column('state_code', sa.String(length=2), nullable=True))
    op.add_column('franchises', sa.Column('pan', sa.String(length=15), nullable=True))
    op.add_column('franchises', sa.Column('bank_name', sa.String(length=120), nullable=True))
    op.add_column('franchises', sa.Column('bank_account', sa.String(length=40), nullable=True))
    op.add_column('franchises', sa.Column('bank_ifsc', sa.String(length=20), nullable=True))

    # Buyer GST identity
    op.add_column('customers', sa.Column('gstin', sa.String(length=20), nullable=True))
    op.add_column('customers', sa.Column('state', sa.String(length=100), nullable=True))
    op.add_column('customers', sa.Column('state_code', sa.String(length=2), nullable=True))

    # Product HSN/SAC
    op.add_column('products', sa.Column('hsn_code', sa.String(length=20), nullable=True))

    # Invoice buyer snapshot + tax split
    op.add_column('invoices', sa.Column('customer_address', sa.String(length=500), nullable=True))
    op.add_column('invoices', sa.Column('customer_state', sa.String(length=100), nullable=True))
    op.add_column('invoices', sa.Column('place_of_supply', sa.String(length=100), nullable=True))
    op.add_column('invoices', sa.Column('reverse_charge', sa.Boolean(), server_default=sa.text('false'), nullable=False))
    op.add_column('invoices', sa.Column('cgst', sa.Numeric(precision=14, scale=2), server_default=sa.text('0'), nullable=False))
    op.add_column('invoices', sa.Column('sgst', sa.Numeric(precision=14, scale=2), server_default=sa.text('0'), nullable=False))
    op.add_column('invoices', sa.Column('igst', sa.Numeric(precision=14, scale=2), server_default=sa.text('0'), nullable=False))


def downgrade() -> None:
    for col in ('igst', 'sgst', 'cgst', 'reverse_charge', 'place_of_supply', 'customer_state', 'customer_address'):
        op.drop_column('invoices', col)
    op.drop_column('products', 'hsn_code')
    for col in ('state_code', 'state', 'gstin'):
        op.drop_column('customers', col)
    for col in ('bank_ifsc', 'bank_account', 'bank_name', 'pan', 'state_code', 'state', 'gstin'):
        op.drop_column('franchises', col)
