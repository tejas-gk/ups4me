"""document_tokens: public shareable PDF links

Revision ID: a4b5c6d7e8f9
Revises: f3a4b5c6d7e8
Create Date: 2026-08-17 19:30:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = 'a4b5c6d7e8f9'
down_revision: Union[str, None] = 'f3a4b5c6d7e8'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'document_tokens',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('token', sa.String(length=64), nullable=False),
        sa.Column('doc_type', sa.String(length=30), nullable=False),
        sa.Column('ref_id', sa.UUID(), nullable=False),
        sa.Column('is_active', sa.Boolean(), server_default=sa.text('true'), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_document_tokens')),
    )
    op.create_index(op.f('ix_document_tokens_token'), 'document_tokens', ['token'], unique=True)
    op.create_index(op.f('ix_document_tokens_ref_id'), 'document_tokens', ['ref_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_document_tokens_ref_id'), table_name='document_tokens')
    op.drop_index(op.f('ix_document_tokens_token'), table_name='document_tokens')
    op.drop_table('document_tokens')
