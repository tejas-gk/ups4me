"""installation flow: checklist, report, warranty

Revision ID: c2d3e4f5a6b7
Revises: b1c2d3e4f5a6
Create Date: 2026-07-12 22:10:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = 'c2d3e4f5a6b7'
down_revision: Union[str, None] = 'b1c2d3e4f5a6'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        'installation_jobs',
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
    )

    op.create_table(
        'job_checklist_items',
        sa.Column('installation_job_id', sa.UUID(), nullable=False),
        sa.Column('order', sa.Integer(), nullable=False),
        sa.Column('label', sa.String(length=300), nullable=False),
        sa.Column('required', sa.Boolean(), nullable=False),
        sa.Column('checked', sa.Boolean(), nullable=False),
        sa.Column('note', sa.String(length=500), nullable=True),
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['installation_job_id'], ['installation_jobs.id'], name=op.f('fk_job_checklist_items_installation_job_id_installation_jobs'), ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_job_checklist_items')),
    )
    op.create_index(op.f('ix_job_checklist_items_installation_job_id'), 'job_checklist_items', ['installation_job_id'], unique=False)

    op.create_table(
        'installation_reports',
        sa.Column('installation_job_id', sa.UUID(), nullable=False),
        sa.Column('input_voltage', sa.Numeric(precision=6, scale=1), nullable=True),
        sa.Column('output_voltage', sa.Numeric(precision=6, scale=1), nullable=True),
        sa.Column('load_percent', sa.Numeric(precision=5, scale=1), nullable=True),
        sa.Column('battery_backup_min', sa.Integer(), nullable=True),
        sa.Column('ups4me_serial', sa.String(length=100), nullable=True),
        sa.Column('vendor_serial', sa.String(length=100), nullable=True),
        sa.Column('warranty_months', sa.Integer(), nullable=False),
        sa.Column('remarks', sa.String(length=1000), nullable=True),
        sa.Column('commissioned_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('data', postgresql.JSONB(astext_type=sa.Text()), server_default=sa.text("'{}'::jsonb"), nullable=False),
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['installation_job_id'], ['installation_jobs.id'], name=op.f('fk_installation_reports_installation_job_id_installation_jobs'), ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_installation_reports')),
    )
    op.create_index(op.f('ix_installation_reports_installation_job_id'), 'installation_reports', ['installation_job_id'], unique=True)

    op.create_table(
        'warranties',
        sa.Column('franchise_id', sa.UUID(), nullable=False),
        sa.Column('installation_job_id', sa.UUID(), nullable=False),
        sa.Column('customer_id', sa.UUID(), nullable=False),
        sa.Column('ups4me_serial', sa.String(length=100), nullable=True),
        sa.Column('product_name', sa.String(length=200), nullable=True),
        sa.Column('months', sa.Integer(), nullable=False),
        sa.Column('start_date', sa.Date(), nullable=False),
        sa.Column('end_date', sa.Date(), nullable=False),
        sa.Column('registered_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False),
        sa.Column('id', sa.UUID(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['franchise_id'], ['franchises.id'], name=op.f('fk_warranties_franchise_id_franchises'), ondelete='RESTRICT'),
        sa.ForeignKeyConstraint(['installation_job_id'], ['installation_jobs.id'], name=op.f('fk_warranties_installation_job_id_installation_jobs'), ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['customer_id'], ['customers.id'], name=op.f('fk_warranties_customer_id_customers'), ondelete='RESTRICT'),
        sa.PrimaryKeyConstraint('id', name=op.f('pk_warranties')),
    )
    op.create_index(op.f('ix_warranties_franchise_id'), 'warranties', ['franchise_id'], unique=False)
    op.create_index(op.f('ix_warranties_installation_job_id'), 'warranties', ['installation_job_id'], unique=True)
    op.create_index(op.f('ix_warranties_customer_id'), 'warranties', ['customer_id'], unique=False)
    op.create_index(op.f('ix_warranties_ups4me_serial'), 'warranties', ['ups4me_serial'], unique=False)


def downgrade() -> None:
    op.drop_table('warranties')
    op.drop_table('installation_reports')
    op.drop_table('job_checklist_items')
    op.drop_column('installation_jobs', 'completed_at')
