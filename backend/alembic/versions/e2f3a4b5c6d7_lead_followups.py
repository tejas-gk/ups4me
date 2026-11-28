"""lead_followups: multiple schedulable/completable follow-ups per lead

Revision ID: e2f3a4b5c6d7
Revises: d1e2f3a4b5c6
Create Date: 2026-08-17 18:40:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'e2f3a4b5c6d7'
down_revision: Union[str, None] = 'd1e2f3a4b5c6'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'lead_followups',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('lead_id', sa.UUID(), nullable=False),
        sa.Column('due_on', sa.Date(), nullable=False),
        sa.Column('status', sa.String(length=20), server_default='open', nullable=False),
        sa.Column('note', sa.String(length=500), nullable=True),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['lead_id'], ['leads.id'],
            name=op.f('fk_lead_followups_lead_id_leads'), ondelete='CASCADE',
        ),
        sa.ForeignKeyConstraint(
            ['created_by_id'], ['users.id'],
            name=op.f('fk_lead_followups_created_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_lead_followups')),
    )
    op.create_index(op.f('ix_lead_followups_lead_id'), 'lead_followups', ['lead_id'])
    op.create_index(op.f('ix_lead_followups_due_on'), 'lead_followups', ['due_on'])
    op.create_index(op.f('ix_lead_followups_status'), 'lead_followups', ['status'])


def downgrade() -> None:
    op.drop_index(op.f('ix_lead_followups_status'), table_name='lead_followups')
    op.drop_index(op.f('ix_lead_followups_due_on'), table_name='lead_followups')
    op.drop_index(op.f('ix_lead_followups_lead_id'), table_name='lead_followups')
    op.drop_table('lead_followups')
