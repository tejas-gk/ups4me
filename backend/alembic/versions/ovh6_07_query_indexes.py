"""add composite indexes for list/report queries

Revision ID: ovh6_07_query_indexes
Revises: ovh6_06_document_link_expiry
"""

from collections.abc import Sequence

from alembic import op

revision: str = "ovh6_07_query_indexes"
down_revision: str | None = "ovh6_06_document_link_expiry"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

_INDEXES = (
    ("ix_invoices_franchise_issued_at", "invoices", ("franchise_id", "issued_at")),
    ("ix_invoices_franchise_status_issued_at", "invoices", ("franchise_id", "status", "issued_at")),
    ("ix_invoices_customer_issued_at", "invoices", ("customer_id", "issued_at")),
    ("ix_orders_franchise_created_at", "orders", ("franchise_id", "created_at")),
    ("ix_orders_owner_created_at", "orders", ("owner_id", "created_at")),
    ("ix_orders_customer_created_at", "orders", ("customer_id", "created_at")),
    (
        "ix_service_requests_franchise_created_at",
        "service_requests",
        ("franchise_id", "created_at"),
    ),
    ("ix_service_requests_customer_created_at", "service_requests", ("customer_id", "created_at")),
    (
        "ix_service_requests_technician_created_at",
        "service_requests",
        ("technician_id", "created_at"),
    ),
    ("ix_service_requests_status_created_at", "service_requests", ("status", "created_at")),
    ("ix_audit_logs_franchise_created_at", "audit_logs", ("franchise_id", "created_at")),
    ("ix_audit_logs_actor_created_at", "audit_logs", ("actor_user_id", "created_at")),
    ("ix_customers_franchise_name", "customers", ("franchise_id", "name")),
)


def upgrade() -> None:
    for name, table, columns in _INDEXES:
        op.create_index(name, table, list(columns))


def downgrade() -> None:
    for name, table, _ in reversed(_INDEXES):
        op.drop_index(name, table_name=table)
