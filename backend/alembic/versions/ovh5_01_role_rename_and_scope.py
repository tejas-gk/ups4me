"""role rename (warehouse->warehouse_manager, franchisee->franchise_manager) +
optional-scope for customer_support + new mobile executive roles in the CHECK

Revision ID: ovh5_01_role_rename_and_scope
Revises: ovh4_01_notif_multichannel
Create Date: 2026-09-05 10:00:00.000000

NOTE on downgrade: this restores the pre-batch12 franchise_scope CHECK, which does
not know the three new roles (warehouse_executive, franchise_executive,
logistics_executive). Any users with those roles must be removed/reassigned BEFORE
downgrading or the CHECK recreation will fail.
"""
from typing import Sequence, Union

from alembic import op


revision: str = 'ovh5_01_role_rename_and_scope'
down_revision: Union[str, None] = 'ovh4_01_notif_multichannel'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


# Pre-batch12 CHECK (finance optional; only 'warehouse'/'franchisee' field roles).
_OLD_CHECK = (
    "(role = 'finance') "
    "OR (role IN ('admin', 'ho_executive', 'warehouse') AND franchise_id IS NULL) "
    "OR (role NOT IN ('admin', 'ho_executive', 'finance', 'warehouse') AND franchise_id IS NOT NULL)"
)
# batch12 CHECK: finance + customer_support optional; admin/ho_executive/
# warehouse_manager/warehouse_executive unbound; everything else bound.
_NEW_CHECK = (
    "(role IN ('finance', 'customer_support')) "
    "OR (role IN ('admin', 'ho_executive', 'warehouse_manager', 'warehouse_executive') "
    "AND franchise_id IS NULL) "
    "OR (role NOT IN ('admin', 'ho_executive', 'finance', 'warehouse_manager', "
    "'warehouse_executive', 'customer_support') AND franchise_id IS NOT NULL)"
)

_RENAMES = (
    ("warehouse", "warehouse_manager"),
    ("franchisee", "franchise_manager"),
)


def _rename_roles(mapping):
    # The old CHECK is dropped around these updates (see up/downgrade order).
    for old, new in mapping:
        op.execute(f"UPDATE users SET role = '{new}' WHERE role = '{old}'")
        op.execute(
            f"UPDATE notification_routing_rules SET target_role = '{new}' "
            f"WHERE target_role = '{old}'"
        )
        # product_type_fields.routing may embed role strings (role_below /
        # role_at_or_above / dropdown option verdicts). JSON string values are quoted,
        # so a quoted-token text replace is precise (won't touch '{new}' which differs).
        op.execute(
            "UPDATE product_type_fields "
            f"SET routing = replace(routing::text, '\"{old}\"', '\"{new}\"')::jsonb "
            f"WHERE routing::text LIKE '%\"{old}\"%'"
        )


def upgrade() -> None:
    # Drop the CHECK first: no single CHECK tolerates both the pre- and post-rename
    # role strings simultaneously, so migrate the data with the constraint absent.
    op.drop_constraint(op.f('ck_users_franchise_scope'), 'users', type_='check')
    _rename_roles(_RENAMES)
    op.create_check_constraint('franchise_scope', 'users', _NEW_CHECK)


def downgrade() -> None:
    op.drop_constraint(op.f('ck_users_franchise_scope'), 'users', type_='check')
    _rename_roles(tuple((new, old) for old, new in _RENAMES))
    op.create_check_constraint('franchise_scope', 'users', _OLD_CHECK)
