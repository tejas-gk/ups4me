"""quotation revisions + delivery commitment

Revision ID: f1a2b3c4d5e6
Revises: e0f1a2b3c4d5
Create Date: 2026-07-20 23:40:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'f1a2b3c4d5e6'
down_revision: Union[str, None] = 'e0f1a2b3c4d5'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # #10 Delivery commitment (quotation → order → actual delivered date)
    op.add_column('quotations', sa.Column('delivery_committed_on', sa.Date(), nullable=True))
    op.add_column(
        'quotations',
        sa.Column('revision_count', sa.Integer(), server_default=sa.text('0'), nullable=False),
    )
    op.add_column('orders', sa.Column('delivery_committed_on', sa.Date(), nullable=True))
    op.add_column('orders', sa.Column('delivered_on', sa.Date(), nullable=True))

    # #12 Quote revision history
    op.create_table(
        'quotation_revisions',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('quotation_id', sa.UUID(), nullable=False),
        sa.Column('revision_number', sa.Integer(), nullable=False),
        sa.Column('status_at', sa.String(length=20), nullable=False),
        sa.Column('subtotal', sa.Numeric(precision=14, scale=2), nullable=False),
        sa.Column('discount_total', sa.Numeric(precision=14, scale=2), nullable=False),
        sa.Column('gst_total', sa.Numeric(precision=14, scale=2), nullable=False),
        sa.Column('total', sa.Numeric(precision=14, scale=2), nullable=False),
        sa.Column(
            'lines',
            postgresql.JSONB(astext_type=sa.Text()),
            server_default=sa.text("'[]'::jsonb"),
            nullable=False,
        ),
        sa.Column('changed_by_id', sa.UUID(), nullable=True),
        sa.Column('reason', sa.String(length=500), nullable=True),
        sa.Column('is_deviation', sa.Boolean(), server_default=sa.text('false'), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['quotation_id'], ['quotations.id'],
            name=op.f('fk_quotation_revisions_quotation_id_quotations'), ondelete='CASCADE',
        ),
        sa.ForeignKeyConstraint(
            ['changed_by_id'], ['users.id'],
            name=op.f('fk_quotation_revisions_changed_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_quotation_revisions')),
        sa.UniqueConstraint(
            'quotation_id', 'revision_number',
            name='uq_quotation_revisions_quotation_id_revision_number',
        ),
    )
    op.create_index(
        op.f('ix_quotation_revisions_quotation_id'), 'quotation_revisions', ['quotation_id'],
    )


def downgrade() -> None:
    op.drop_index(op.f('ix_quotation_revisions_quotation_id'), table_name='quotation_revisions')
    op.drop_table('quotation_revisions')
    op.drop_column('orders', 'delivered_on')
    op.drop_column('orders', 'delivery_committed_on')
    op.drop_column('quotations', 'revision_count')
    op.drop_column('quotations', 'delivery_committed_on')
