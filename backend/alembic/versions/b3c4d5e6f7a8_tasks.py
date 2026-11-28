"""workflow task engine (tasks table)

Revision ID: b3c4d5e6f7a8
Revises: a2b3c4d5e6f7
Create Date: 2026-07-22 10:10:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'b3c4d5e6f7a8'
down_revision: Union[str, None] = 'a2b3c4d5e6f7'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'tasks',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('franchise_id', sa.UUID(), nullable=True),
        sa.Column('task_type', sa.String(length=40), nullable=False),
        sa.Column('title', sa.String(length=200), nullable=False),
        sa.Column('description', sa.Text(), nullable=True),
        sa.Column('status', sa.String(length=20), server_default=sa.text("'open'"), nullable=False),
        sa.Column('department', sa.String(length=30), nullable=False),
        sa.Column('assigned_to_id', sa.UUID(), nullable=True),
        sa.Column('assigned_by_id', sa.UUID(), nullable=True),
        sa.Column('assigned_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('related_type', sa.String(length=30), nullable=True),
        sa.Column('related_id', sa.UUID(), nullable=True),
        sa.Column('due_on', sa.Date(), nullable=True),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            'data', postgresql.JSONB(astext_type=sa.Text()),
            server_default=sa.text("'{}'::jsonb"), nullable=False,
        ),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(
            ['franchise_id'], ['franchises.id'],
            name=op.f('fk_tasks_franchise_id_franchises'), ondelete='RESTRICT',
        ),
        sa.ForeignKeyConstraint(
            ['assigned_to_id'], ['users.id'],
            name=op.f('fk_tasks_assigned_to_id_users'), ondelete='SET NULL',
        ),
        sa.ForeignKeyConstraint(
            ['assigned_by_id'], ['users.id'],
            name=op.f('fk_tasks_assigned_by_id_users'), ondelete='SET NULL',
        ),
        sa.ForeignKeyConstraint(
            ['created_by_id'], ['users.id'],
            name=op.f('fk_tasks_created_by_id_users'), ondelete='SET NULL',
        ),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_tasks')),
    )
    op.create_index(op.f('ix_tasks_franchise_id'), 'tasks', ['franchise_id'])
    op.create_index(op.f('ix_tasks_status'), 'tasks', ['status'])
    op.create_index(op.f('ix_tasks_department'), 'tasks', ['department'])
    op.create_index(op.f('ix_tasks_assigned_to_id'), 'tasks', ['assigned_to_id'])
    op.create_index(op.f('ix_tasks_due_on'), 'tasks', ['due_on'])
    op.create_index('ix_tasks_related', 'tasks', ['related_type', 'related_id'])


def downgrade() -> None:
    op.drop_index('ix_tasks_related', table_name='tasks')
    op.drop_index(op.f('ix_tasks_due_on'), table_name='tasks')
    op.drop_index(op.f('ix_tasks_assigned_to_id'), table_name='tasks')
    op.drop_index(op.f('ix_tasks_department'), table_name='tasks')
    op.drop_index(op.f('ix_tasks_status'), table_name='tasks')
    op.drop_index(op.f('ix_tasks_franchise_id'), table_name='tasks')
    op.drop_table('tasks')
