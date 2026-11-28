"""lead requirement line-items + delivery window; drop capacity_kva

Revision ID: f7a8b9c0d1e2
Revises: e6f7a8b9c0d1
Create Date: 2026-08-08 10:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'f7a8b9c0d1e2'
down_revision: Union[str, None] = 'e6f7a8b9c0d1'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'lead_requirement_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('lead_id', sa.UUID(), nullable=False),
        sa.Column('item_type', sa.String(length=20), nullable=False),
        sa.Column('quantity', sa.Integer(), server_default=sa.text('1'), nullable=False),
        sa.Column('ups_capacity_kva', sa.Numeric(precision=8, scale=2), nullable=True),
        sa.Column('ups_voltage', sa.String(length=20), nullable=True),
        sa.Column('battery_ah', sa.Numeric(precision=8, scale=2), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['lead_id'], ['leads.id'],
            name=op.f('fk_lead_requirement_items_lead_id_leads'), ondelete='CASCADE',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_lead_requirement_items')),
    )
    op.create_index(
        op.f('ix_lead_requirement_items_lead_id'), 'lead_requirement_items', ['lead_id'],
    )
    op.add_column('leads', sa.Column('delivery_within_days', sa.Integer(), nullable=True))
    op.drop_column('leads', 'capacity_kva')


def downgrade() -> None:
    op.add_column('leads', sa.Column('capacity_kva', sa.Numeric(precision=8, scale=2), nullable=True))
    op.drop_column('leads', 'delivery_within_days')
    op.drop_index(op.f('ix_lead_requirement_items_lead_id'), table_name='lead_requirement_items')
    op.drop_table('lead_requirement_items')
