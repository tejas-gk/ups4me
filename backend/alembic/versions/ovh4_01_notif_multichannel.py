"""notifications: multi-channel routing rules + template meta/is_default

Revision ID: ovh4_01_notif_multichannel
Revises: ovh3_06_audit_owner_payment
Create Date: 2026-09-02 14:00:00.000000
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql


revision: str = 'ovh4_01_notif_multichannel'
down_revision: Union[str, None] = 'ovh3_06_audit_owner_payment'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- notification_routing_rules: single connector -> channels[] ---
    op.add_column(
        'notification_routing_rules',
        sa.Column('channels', postgresql.ARRAY(sa.String(length=30)),
                  server_default=sa.text("'{}'"), nullable=False),
    )
    # Merge duplicate per-connector rows into one row per (event, target), collecting
    # channels; a rule is enabled if any of its merged rows was enabled.
    op.execute("""
        WITH grouped AS (
          SELECT min(id::text) AS keep_id,
                 array_agg(DISTINCT connector) AS chans,
                 bool_or(is_enabled) AS any_enabled
          FROM notification_routing_rules
          GROUP BY event_key, target_type,
                   COALESCE(target_role, ''),
                   COALESCE(target_user_id, '00000000-0000-0000-0000-000000000000'::uuid)
        )
        UPDATE notification_routing_rules r
           SET channels = g.chans, is_enabled = g.any_enabled
          FROM grouped g
         WHERE r.id::text = g.keep_id
    """)
    # Delete the now-redundant duplicate rows (those never assigned channels).
    op.execute("DELETE FROM notification_routing_rules WHERE channels = '{}'")
    op.drop_column('notification_routing_rules', 'connector')

    # --- notification_templates: whatsapp/structured config + default tracking ---
    op.add_column('notification_templates', sa.Column('meta', postgresql.JSONB(), nullable=True))
    op.add_column(
        'notification_templates',
        sa.Column('is_default', sa.Boolean(), server_default=sa.text('true'), nullable=False),
    )
    op.alter_column('notification_templates', 'subject',
                    existing_type=sa.String(length=300), nullable=True)


def downgrade() -> None:
    op.alter_column('notification_templates', 'subject',
                    existing_type=sa.String(length=300), nullable=False)
    op.drop_column('notification_templates', 'is_default')
    op.drop_column('notification_templates', 'meta')

    op.add_column(
        'notification_routing_rules',
        sa.Column('connector', sa.String(length=30), nullable=True),
    )
    # Explode channels back to one row per (rule, channel).
    op.execute("""
        UPDATE notification_routing_rules
           SET connector = COALESCE(channels[1], 'in_app')
    """)
    op.execute("""
        INSERT INTO notification_routing_rules
            (id, event_key, connector, target_type, target_role, target_user_id, is_enabled, created_at, updated_at)
        SELECT gen_random_uuid(), event_key, unnest(channels[2:array_length(channels,1)]),
               target_type, target_role, target_user_id, is_enabled, now(), now()
          FROM notification_routing_rules
         WHERE array_length(channels, 1) > 1
    """)
    op.alter_column('notification_routing_rules', 'connector',
                    existing_type=sa.String(length=30), nullable=False)
    op.drop_column('notification_routing_rules', 'channels')
