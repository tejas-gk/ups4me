"""service checklist + commissioning report + media tables

Revision ID: ovh2_08_service_report
Revises: ovh2_07_service_request
Create Date: 2026-08-19 12:40:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'ovh2_08_service_report'
down_revision: Union[str, None] = 'ovh2_07_service_request'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'service_checklist_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_request_id', sa.UUID(), nullable=False),
        sa.Column('order', sa.Integer(), nullable=False, server_default=sa.text('0')),
        sa.Column('label', sa.String(length=200), nullable=False),
        sa.Column('required', sa.Boolean(), nullable=False, server_default=sa.text('true')),
        sa.Column('checked', sa.Boolean(), nullable=False, server_default=sa.text('false')),
        sa.Column('note', sa.String(length=300), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_request_id'], ['service_requests.id'], name=op.f('fk_service_checklist_items_service_request_id_service_requests'), ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_service_checklist_items')),
    )
    op.create_index(op.f('ix_service_checklist_items_service_request_id'), 'service_checklist_items', ['service_request_id'])

    op.create_table(
        'service_reports',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_request_id', sa.UUID(), nullable=False),
        sa.Column('issue_summary', sa.Text(), nullable=True),
        sa.Column('fix_summary', sa.Text(), nullable=True),
        sa.Column('remarks', sa.Text(), nullable=True),
        sa.Column('commissioned_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_request_id'], ['service_requests.id'], name=op.f('fk_service_reports_service_request_id_service_requests'), ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_service_reports')),
        sa.UniqueConstraint('service_request_id', name=op.f('uq_service_reports_service_request_id')),
    )
    op.create_index(op.f('ix_service_reports_service_request_id'), 'service_reports', ['service_request_id'])

    op.create_table(
        'service_report_items',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_report_id', sa.UUID(), nullable=False),
        sa.Column('product_id', sa.UUID(), nullable=True),
        sa.Column('description', sa.String(length=300), nullable=False),
        sa.Column('note', sa.Text(), nullable=True),
        sa.Column('readings', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_report_id'], ['service_reports.id'], name=op.f('fk_service_report_items_service_report_id_service_reports'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['product_id'], ['products.id'], name=op.f('fk_service_report_items_product_id_products'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_service_report_items')),
    )
    op.create_index(op.f('ix_service_report_items_service_report_id'), 'service_report_items', ['service_report_id'])

    op.create_table(
        'service_media',
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('service_request_id', sa.UUID(), nullable=False),
        sa.Column('kind', sa.String(length=20), nullable=False),
        sa.Column('content_type', sa.String(length=60), nullable=False),
        sa.Column('caption', sa.String(length=200), nullable=True),
        sa.Column('data', sa.LargeBinary(), nullable=False),
        sa.Column('created_by_id', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['service_request_id'], ['service_requests.id'], name=op.f('fk_service_media_service_request_id_service_requests'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['created_by_id'], ['users.id'], name=op.f('fk_service_media_created_by_id_users'), ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_service_media')),
    )
    op.create_index(op.f('ix_service_media_service_request_id'), 'service_media', ['service_request_id'])


def downgrade() -> None:
    op.drop_index(op.f('ix_service_media_service_request_id'), table_name='service_media')
    op.drop_table('service_media')
    op.drop_index(op.f('ix_service_report_items_service_report_id'), table_name='service_report_items')
    op.drop_table('service_report_items')
    op.drop_index(op.f('ix_service_reports_service_request_id'), table_name='service_reports')
    op.drop_table('service_reports')
    op.drop_index(op.f('ix_service_checklist_items_service_request_id'), table_name='service_checklist_items')
    op.drop_table('service_checklist_items')
