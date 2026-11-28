"""Batch13 — the eight fixes:

1. follow-up dates cannot be in the past
2. a lead reaches 'quotation sent' only behind an APPROVED quotation
3. 'negotiation' is reachable only when the quotation carries a discount
4. quotation prices come from the product ledger, never the request
5. a discounted quotation is approved by the HO Executive and nobody else
6. purchase orders / dispatches can be edited + cancelled only before approval
7. GSTIN/PAN/IFSC/HSN/phone/code formats fail with an explanatory message
"""

from __future__ import annotations

from datetime import date, timedelta
from decimal import Decimal

import pytest

from app.core.security import hash_password
from app.models.product import Product
from app.models.user import User
from app.models.vendor import Vendor
from tests.conftest import login


async def _mk_user(db, email, role, franchise_id, name="User"):
    u = User(
        email=email,
        full_name=name,
        role=role,
        franchise_id=franchise_id,
        password_hash=hash_password("Pass1234"),
        is_active=True,
        is_verified=True,
    )
    db.add(u)
    await db.commit()
    return u


async def _mk_product(db, *, code="P1", mrp="1000.00", gst="18.00"):
    p = Product(
        code=code,
        name=f"Product {code}",
        mrp=Decimal(mrp),
        gst_percent=Decimal(gst),
        is_active=True,
    )
    db.add(p)
    await db.commit()
    return p


def _auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


# --------------------------------------------------------------------------
# Item 1 — no past follow-up dates
# --------------------------------------------------------------------------
async def test_lead_cannot_be_created_with_a_past_follow_up(app_client, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    yesterday = (date.today() - timedelta(days=1)).isoformat()
    r = await app_client.post(
        "/leads", headers=h, json={"customer_name": "Past", "next_follow_up": yesterday}
    )
    assert r.status_code == 422, r.text
    assert "cannot be in the past" in r.text


async def test_followup_rejects_a_past_due_date_but_accepts_today(app_client, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    lead = (await app_client.post("/leads", headers=h, json={"customer_name": "FU"})).json()

    past = await app_client.post(
        f"/leads/{lead['id']}/followups",
        headers=h,
        json={"due_on": (date.today() - timedelta(days=3)).isoformat()},
    )
    assert past.status_code == 422, past.text
    assert "cannot be in the past" in past.text

    today = await app_client.post(
        f"/leads/{lead['id']}/followups",
        headers=h,
        json={"due_on": date.today().isoformat()},
    )
    assert today.status_code in (200, 201), today.text


# --------------------------------------------------------------------------
# Items 2–5 — the quotation-backed lead funnel
# --------------------------------------------------------------------------
async def _lead_at_qualified(app_client, h, name="Funnel"):
    """A quotation can only be raised against a QUALIFIED lead."""
    lead = (await app_client.post("/leads", headers=h, json={"customer_name": name})).json()
    for status in ("contacted", "qualified"):
        r = await app_client.post(
            f"/leads/{lead['id']}/transition", headers=h, json={"status": status}
        )
        assert r.status_code == 200, r.text
    return lead


async def _lead_id(app_client, h, name="Quote Lead"):
    return (await _lead_at_qualified(app_client, h, name))["id"]


async def test_quotation_sent_requires_an_approved_quotation(app_client, db, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    product = await _mk_product(db, code="QS1")
    lead = await _lead_at_qualified(app_client, h, "NoQuote")

    # No quotation at all.
    r = await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "quotation_sent"}
    )
    assert r.status_code == 409, r.text
    assert "Generate a quotation" in r.text

    # A DISCOUNTED quote lands in `submitted` — still not approved.
    quote = (
        await app_client.post(
            "/quotations",
            headers=h,
            json={
                "customer_name": "NoQuote",
                "lead_id": lead["id"],
                "lines": [
                    {"product_id": str(product.id), "quantity": 1, "discount_percent": 10}
                ],
            },
        )
    ).json()
    assert quote["status"] == "submitted", quote
    r = await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "quotation_sent"}
    )
    assert r.status_code == 409, r.text
    assert "must be approved" in r.text


async def test_quotation_sent_allowed_once_approved(app_client, db, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    product = await _mk_product(db, code="QS2")
    lead = await _lead_at_qualified(app_client, h, "Approved")
    # Zero discount → auto-approved on creation.
    quote = (
        await app_client.post(
            "/quotations",
            headers=h,
            json={
                "customer_name": "Approved",
                "lead_id": lead["id"],
                "lines": [{"product_id": str(product.id), "quantity": 2}],
            },
        )
    ).json()
    assert quote["status"] == "approved", quote
    r = await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "quotation_sent"}
    )
    assert r.status_code == 200, r.text
    assert r.json()["status"] == "quotation_sent"


async def test_negotiation_needs_a_discount_and_won_can_skip_it(app_client, db, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    product = await _mk_product(db, code="NEG1")
    lead = await _lead_at_qualified(app_client, h, "NoDisc")
    await app_client.post(
        "/quotations",
        headers=h,
        json={
            "customer_name": "NoDisc",
            "lead_id": lead["id"],
            "lines": [{"product_id": str(product.id), "quantity": 1}],
        },
    )
    await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "quotation_sent"}
    )

    # Undiscounted → negotiation is not a legal step.
    r = await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "negotiation"}
    )
    assert r.status_code == 409, r.text
    assert "only applies when the quotation includes a discount" in r.text

    # …and the normal flow goes straight to won.
    r = await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "won"}
    )
    assert r.status_code == 200, r.text
    assert r.json()["status"] == "won"


async def test_negotiation_allowed_when_the_quotation_is_discounted(app_client, db, seed):
    fa = seed["fa"]
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    await _mk_user(db, "hoexec@example.com", "ho_executive", None, "HO Exec")
    ho = _auth(await login(app_client, "hoexec@example.com", "Pass1234"))
    product = await _mk_product(db, code="NEG2")
    lead = await _lead_at_qualified(app_client, h, "Disc")
    quote = (
        await app_client.post(
            "/quotations",
            headers=h,
            json={
                "customer_name": "Disc",
                "lead_id": lead["id"],
                "franchise_id": str(fa.id),
                "lines": [
                    {"product_id": str(product.id), "quantity": 1, "discount_percent": 15}
                ],
            },
        )
    ).json()
    approve = await app_client.post(
        f"/quotations/{quote['id']}/transition", headers=ho, json={"status": "approved"}
    )
    assert approve.status_code == 200, approve.text
    await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "quotation_sent"}
    )
    r = await app_client.post(
        f"/leads/{lead['id']}/transition", headers=h, json={"status": "negotiation"}
    )
    assert r.status_code == 200, r.text
    assert r.json()["status"] == "negotiation"


# --------------------------------------------------------------------------
# Item 4 — the ledger owns the price
# --------------------------------------------------------------------------
async def test_quotation_price_comes_from_the_ledger_not_the_request(app_client, db, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    product = await _mk_product(db, code="LEDG", mrp="5000.00", gst="18.00")
    resp = await app_client.post(
        "/quotations",
        headers=h,
        json={
            "customer_name": "Ledger",
            "lead_id": await _lead_id(app_client, h, "Ledger"),
            "lines": [
                # A manipulated price must be ignored outright.
                {"product_id": str(product.id), "quantity": 2, "unit_price": 1},
            ],
        },
    )
    assert resp.status_code == 201, resp.text
    quote = resp.json()
    assert quote["lines"][0]["unit_price"] == 5000.0, quote["lines"]
    assert quote["subtotal"] == 10000.0, quote
    assert quote["total"] == 11800.0, quote


async def test_amending_a_quotation_cannot_change_the_price(app_client, db, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    product = await _mk_product(db, code="LEDG2", mrp="2000.00", gst="18.00")
    quote = (
        await app_client.post(
            "/quotations",
            headers=h,
            json={
                "customer_name": "Amend",
                "lead_id": await _lead_id(app_client, h, "Amend"),
                "lines": [{"product_id": str(product.id), "quantity": 1}],
            },
        )
    ).json()
    amended = await app_client.patch(
        f"/quotations/{quote['id']}",
        headers=h,
        json={
            "reason": "Price grab",
            "lines": [
                {"product_id": str(product.id), "quantity": 1, "unit_price": 1, "discount_percent": 0}
            ],
        },
    )
    assert amended.status_code == 200, amended.text
    assert amended.json()["lines"][0]["unit_price"] == 2000.0, amended.json()["lines"]


# --------------------------------------------------------------------------
# Item 5 — only the HO Executive approves a discount
# --------------------------------------------------------------------------
@pytest.mark.parametrize(
    "role,email,allowed",
    [
        ("ho_executive", "ho2@example.com", True),
        ("finance", "fin2@example.com", False),
    ],
)
async def test_only_ho_executive_approves_a_discounted_quotation(
    app_client, db, seed, role, email, allowed
):
    fa = seed["fa"]
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    await _mk_user(db, email, role, None, role)
    actor = _auth(await login(app_client, email, "Pass1234"))
    product = await _mk_product(db, code=f"DISC-{role}")
    quote = (
        await app_client.post(
            "/quotations",
            headers=h,
            json={
                "customer_name": "Disc",
                "franchise_id": str(fa.id),
                "lead_id": await _lead_id(app_client, h, f"Disc {role}"),
                "lines": [
                    {"product_id": str(product.id), "quantity": 1, "discount_percent": 20}
                ],
            },
        )
    ).json()
    assert quote["status"] == "submitted", quote
    r = await app_client.post(
        f"/quotations/{quote['id']}/transition", headers=actor, json={"status": "approved"}
    )
    if allowed:
        assert r.status_code == 200, r.text
    else:
        assert r.status_code == 403, r.text
        assert "Head Office Executive" in r.text


async def test_franchise_manager_cannot_approve_a_discounted_quotation(app_client, db, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    product = await _mk_product(db, code="DISC-FZ")
    quote = (
        await app_client.post(
            "/quotations",
            headers=h,
            json={
                "customer_name": "Disc",
                "lead_id": await _lead_id(app_client, h, "Disc FZ"),
                "lines": [
                    {"product_id": str(product.id), "quantity": 1, "discount_percent": 5}
                ],
            },
        )
    ).json()
    r = await app_client.post(
        f"/quotations/{quote['id']}/transition", headers=h, json={"status": "approved"}
    )
    assert r.status_code == 403, r.text
    assert "Head Office Executive" in r.text


# --------------------------------------------------------------------------
# Item 6 — PO edit/cancel only before approval
# --------------------------------------------------------------------------
async def _po(app_client, db, wh_headers, *, code="PO1"):
    vendor = Vendor(name="Vend", code=f"V-{code}", is_active=True)
    db.add(vendor)
    await db.commit()
    product = await _mk_product(db, code=code)
    r = await app_client.post(
        "/procurement",
        headers=wh_headers,
        json={
            "vendor_id": str(vendor.id),
            "lines": [
                {
                    "product_id": str(product.id),
                    "description": "Line",
                    "quantity": 2,
                    "unit_cost": "100.00",
                }
            ],
        },
    )
    assert r.status_code == 201, r.text
    return r.json(), product


async def test_po_can_be_edited_and_cancelled_while_requested(app_client, db, seed):
    await _mk_user(db, "wh@example.com", "warehouse_manager", None, "WH")
    wh = _auth(await login(app_client, "wh@example.com", "Pass1234"))
    po, product = await _po(app_client, db, wh, code="PO-EDIT")
    assert po["status"] == "requested"
    assert float(po["total_amount"]) == 200.0

    edit = await app_client.patch(
        f"/procurement/{po['id']}",
        headers=wh,
        json={
            "notes": "Revised",
            "lines": [
                {
                    "product_id": str(product.id),
                    "description": "Line",
                    "quantity": 5,
                    "unit_cost": "100.00",
                }
            ],
        },
    )
    assert edit.status_code == 200, edit.text
    assert edit.json()["notes"] == "Revised"
    assert float(edit.json()["total_amount"]) == 500.0

    cancel = await app_client.post(f"/procurement/{po['id']}/cancel", headers=wh)
    assert cancel.status_code == 200, cancel.text
    assert cancel.json()["status"] == "cancelled"


async def test_po_is_frozen_once_approved(app_client, db, seed):
    await _mk_user(db, "wh2@example.com", "warehouse_manager", None, "WH")
    await _mk_user(db, "ho3@example.com", "ho_executive", None, "HO")
    wh = _auth(await login(app_client, "wh2@example.com", "Pass1234"))
    ho = _auth(await login(app_client, "ho3@example.com", "Pass1234"))
    po, product = await _po(app_client, db, wh, code="PO-FROZEN")

    approve = await app_client.post(f"/procurement/{po['id']}/approve", headers=ho)
    assert approve.status_code == 200, approve.text
    assert approve.json()["status"] == "approved"

    edit = await app_client.patch(
        f"/procurement/{po['id']}", headers=wh, json={"notes": "Too late"}
    )
    assert edit.status_code == 409, edit.text
    assert "can only be edited while it is awaiting approval" in edit.text

    cancel = await app_client.post(f"/procurement/{po['id']}/cancel", headers=ho)
    assert cancel.status_code == 409, cancel.text
    assert "can only be cancelled while it is awaiting approval" in cancel.text


# --------------------------------------------------------------------------
# Item 6 — dispatch edit/cancel only before approval
# --------------------------------------------------------------------------
async def test_stock_request_can_be_edited_and_cancelled_before_approval(
    app_client, db, seed
):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    p1 = await _mk_product(db, code="DSP-A")
    p2 = await _mk_product(db, code="DSP-B")
    req = await app_client.post(
        "/dispatch/requests",
        headers=h,
        json={"lines": [{"product_id": str(p1.id), "quantity": 1}]},
    )
    assert req.status_code == 201, req.text
    d = req.json()
    assert d["status"] == "requested"

    edit = await app_client.patch(
        f"/dispatch/{d['id']}",
        headers=h,
        json={"lines": [{"product_id": str(p2.id), "quantity": 4}], "note": "Changed"},
    )
    assert edit.status_code == 200, edit.text
    lines = edit.json()["lines"]
    assert len(lines) == 1 and lines[0]["requested_qty"] == 4, lines

    cancel = await app_client.post(f"/dispatch/{d['id']}/cancel", headers=h)
    assert cancel.status_code == 200, cancel.text
    assert cancel.json()["status"] == "cancelled"


async def test_stock_request_is_frozen_once_approved(app_client, db, seed):
    """Fulfilment approves the request; after that neither edit nor cancel works."""
    from app.models.inventory_item import InventoryItem, InventoryStatus

    await _mk_user(db, "wh3@example.com", "warehouse_manager", None, "WH")
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    wh = _auth(await login(app_client, "wh3@example.com", "Pass1234"))
    product = await _mk_product(db, code="DSP-FROZEN")
    db.add(
        InventoryItem(
            product_id=product.id,
            product_name=product.name,
            owner_franchise_id=None,  # central HO stock
            status=InventoryStatus.IN_STOCK.value,
            ups4me_serial="SER-DSP-1",
        )
    )
    await db.commit()

    d = (
        await app_client.post(
            "/dispatch/requests",
            headers=h,
            json={"lines": [{"product_id": str(product.id), "quantity": 1}]},
        )
    ).json()
    fulfil = await app_client.post(
        f"/dispatch/{d['id']}/fulfill", headers=wh, json={"auto": True}
    )
    assert fulfil.status_code == 200, fulfil.text
    assert fulfil.json()["status"] == "approved"

    edit = await app_client.patch(
        f"/dispatch/{d['id']}", headers=h, json={"note": "Too late"}
    )
    assert edit.status_code == 409, edit.text
    assert "awaiting approval" in edit.text

    cancel = await app_client.post(f"/dispatch/{d['id']}/cancel", headers=wh)
    assert cancel.status_code == 409, cancel.text
    assert "awaiting approval" in cancel.text


async def test_direct_dispatch_stays_cancellable_until_it_ships(app_client, db, seed):
    """A warehouse-initiated dispatch is born approved — it never passes an
    approval step, so the cancel escape hatch must survive."""
    from app.models.inventory_item import InventoryItem, InventoryStatus

    fa = seed["fa"]
    await _mk_user(db, "wh4@example.com", "warehouse_manager", None, "WH")
    wh = _auth(await login(app_client, "wh4@example.com", "Pass1234"))
    product = await _mk_product(db, code="DSP-DIRECT")
    db.add(
        InventoryItem(
            product_id=product.id,
            product_name=product.name,
            owner_franchise_id=None,  # central HO stock
            status=InventoryStatus.IN_STOCK.value,
            ups4me_serial="SER-DSP-2",
        )
    )
    await db.commit()

    d = await app_client.post(
        "/dispatch",
        headers=wh,
        json={
            "franchise_id": str(fa.id),
            "lines": [{"product_id": str(product.id), "quantity": 1}],
        },
    )
    assert d.status_code == 201, d.text
    body = d.json()
    assert body["status"] == "approved" and body["direct"] is True, body

    cancel = await app_client.post(f"/dispatch/{body['id']}/cancel", headers=wh)
    assert cancel.status_code == 200, cancel.text
    assert cancel.json()["status"] == "cancelled"


# --------------------------------------------------------------------------
# Item 7 — format errors say what the format is
# --------------------------------------------------------------------------
async def test_gstin_error_names_the_rule_and_an_example(app_client, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    r = await app_client.post(
        "/customers", headers=h, json={"name": "Bad GST", "gstin": "22AAAA"}
    )
    assert r.status_code == 422, r.text
    detail = r.json()["detail"][0]["msg"]
    assert "GSTIN must be 15 characters" in detail
    assert "22AAAAA0000A1Z5" in detail


async def test_gstin_is_normalised_on_the_way_in(app_client, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    r = await app_client.post(
        "/customers", headers=h, json={"name": "Good GST", "gstin": " 22aaaaa0000a1z5 "}
    )
    assert r.status_code == 201, r.text
    assert r.json()["gstin"] == "22AAAAA0000A1Z5"


async def test_phone_error_names_the_rule(app_client, seed):
    h = _auth(await login(app_client, "fza@example.com", "FzaPass123"))
    r = await app_client.post(
        "/customers", headers=h, json={"name": "Bad phone", "phone": "12345"}
    )
    assert r.status_code == 422, r.text
    assert "10-digit mobile number" in r.json()["detail"][0]["msg"]


async def test_vendor_pan_error_names_the_rule(app_client, db, seed):
    await _mk_user(db, "wh5@example.com", "warehouse_manager", None, "WH")
    wh = _auth(await login(app_client, "wh5@example.com", "Pass1234"))
    r = await app_client.post(
        "/vendors", headers=wh, json={"name": "V", "code": "VX1", "pan": "ABC"}
    )
    assert r.status_code == 422, r.text
    detail = r.json()["detail"][0]["msg"]
    assert "PAN must be 10 characters" in detail
    assert "ABCDE1234F" in detail


async def test_franchise_code_error_names_the_rule(app_client, seed):
    h = _auth(await login(app_client, "admin@example.com", "AdminPass123"))
    r = await app_client.post(
        "/franchises", headers=h, json={"name": "Bad", "code": "TOO LONG"}
    )
    assert r.status_code == 422, r.text
    detail = r.json()["detail"][0]["msg"]
    assert "Franchise code" in detail
