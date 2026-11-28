"""quotation versioning: revision chain + delivery_within_days; drop
delivery_committed_on + revision_count

Revision ID: f3a4b5c6d7e8
Revises: e2f3a4b5c6d7
Create Date: 2026-08-17 19:10:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'f3a4b5c6d7e8'
down_revision: Union[str, None] = 'e2f3a4b5c6d7'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('quotations', sa.Column('delivery_within_days', sa.Integer(), nullable=True))
    op.add_column(
        'quotations',
        sa.Column('revision_number', sa.Integer(), server_default=sa.text('1'), nullable=False),
    )
    op.add_column(
        'quotations',
        sa.Column('is_current', sa.Boolean(), server_default=sa.text('true'), nullable=False),
    )
    op.add_column('quotations', sa.Column('root_id', sa.UUID(), nullable=True))
    op.add_column('quotations', sa.Column('previous_id', sa.UUID(), nullable=True))
    op.create_index(op.f('ix_quotations_is_current'), 'quotations', ['is_current'])
    op.create_index(op.f('ix_quotations_root_id'), 'quotations', ['root_id'])
    op.create_foreign_key(
        op.f('fk_quotations_root_id_quotations'),
        'quotations', 'quotations', ['root_id'], ['id'], ondelete='SET NULL',
    )
    op.create_foreign_key(
        op.f('fk_quotations_previous_id_quotations'),
        'quotations', 'quotations', ['previous_id'], ['id'], ondelete='SET NULL',
    )
    # Existing quotations each become their own rev-1 chain root.
    op.execute("UPDATE quotations SET root_id = id WHERE root_id IS NULL")

    op.drop_column('quotations', 'delivery_committed_on')
    op.drop_column('quotations', 'revision_count')


def downgrade() -> None:
    op.add_column(
        'quotations',
        sa.Column('revision_count', sa.Integer(), server_default=sa.text('0'), nullable=False),
    )
    op.add_column('quotations', sa.Column('delivery_committed_on', sa.Date(), nullable=True))

    op.drop_constraint(op.f('fk_quotations_previous_id_quotations'), 'quotations', type_='foreignkey')
    op.drop_constraint(op.f('fk_quotations_root_id_quotations'), 'quotations', type_='foreignkey')
    op.drop_index(op.f('ix_quotations_root_id'), table_name='quotations')
    op.drop_index(op.f('ix_quotations_is_current'), table_name='quotations')
    op.drop_column('quotations', 'previous_id')
    op.drop_column('quotations', 'root_id')
    op.drop_column('quotations', 'is_current')
    op.drop_column('quotations', 'revision_number')
    op.drop_column('quotations', 'delivery_within_days')
