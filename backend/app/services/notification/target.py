"""Derive a canonical click-through target (type + id) for an in-app notification
from its category + data. Each client maps the canonical ``target_type`` to its
own route prefix (web /installations vs mobile /jobs, /service vs /services, etc.).
Returns ``(None, None)`` when there is no specific entity to open."""

from __future__ import annotations


def compute_target(category: str | None, data: dict | None) -> tuple[str | None, str | None]:
    d = data or {}
    cat = category or ""

    def pick(*keys: str) -> str | None:
        for k in keys:
            v = d.get(k)
            if v:
                return str(v)
        return None

    if cat == "sales":
        return ("lead", pick("lead_id"))
    if cat == "quotation":
        return ("quotation", pick("quotation_id"))
    if cat == "order":
        return ("order", pick("order_id"))
    if cat == "invoice":
        return ("invoice", pick("invoice_id"))
    if cat == "procurement":
        return ("purchase_order", pick("purchase_order_id"))
    if cat == "installation":
        return ("installation", pick("job_id"))
    if cat == "amc":
        return ("amc", pick("amc_id"))
    if cat == "service":
        return ("service", pick("service_id"))
    if cat == "warranty":
        if pick("warranty_id"):
            return ("warranty", pick("warranty_id"))
        if pick("request_id"):
            return ("warranty_approval", pick("request_id"))
        if pick("job_id"):
            return ("installation", pick("job_id"))
        return (None, None)
    if cat == "dispatch":
        return ("dispatch", pick("dispatch_id"))
    if cat == "inventory":
        if pick("dispatch_id"):
            return ("dispatch", pick("dispatch_id"))
        return ("inventory", None)  # franchise stock list
    return (None, None)
