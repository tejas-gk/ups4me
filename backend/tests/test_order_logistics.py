"""Regression: logistics workload must only use the order's own dispatch states.

`Order.dispatch_status` has no "cancelled" (that belongs to the HO→franchise
DispatchOrder enum); referencing it crashed the logistics-executive picker,
auto-assign and order escalation with a 500.
"""

from __future__ import annotations

import uuid

import pytest

from app.models.order import DispatchStatus
from app.services.order_service import _logistics_workload_counts


def test_order_dispatch_status_has_no_cancelled():
    assert not hasattr(DispatchStatus, "CANCELLED")


@pytest.mark.asyncio
async def test_logistics_workload_query_runs(db):
    exec_id = uuid.uuid4()
    assert await _logistics_workload_counts(db, [exec_id]) == {}
    assert await _logistics_workload_counts(db, []) == {}
