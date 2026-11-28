"""Auto lead assignment: least-loaded pool, condition→role routing, the
sales-creator-keeps-own rule, fallbacks, and the enable/disable toggle."""

from __future__ import annotations

from app.core.security import hash_password
from app.models.product_type import ProductType, ProductTypeField
from app.models.user import User
from tests.conftest import login


async def _mk_user(db, email, role, franchise_id, name):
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


async def _mk_conditioned_type(db):
    """A product type with a numeric 'Capacity' field routing >=10 → ho_executive."""
    pt = ProductType(name="Solar", qty_enabled=True, is_active=True, sort=0)
    pt.fields = [
        ProductTypeField(
            name="Capacity",
            datatype="number",
            sort=0,
            routing={
                "threshold": 10,
                "role_below": "sales_executive",
                "role_at_or_above": "ho_executive",
            },
        )
    ]
    db.add(pt)
    await db.commit()
    return pt


def _req(pt_id, **values):
    return {"product_type_id": str(pt_id), "quantity": 1, "values": values}


async def test_auto_assign_least_loaded(app_client, db, seed):
    fa = seed["fa"]
    s1 = await _mk_user(db, "s1@example.com", "sales_executive", fa.id, "Aaa Sales")
    s2 = await _mk_user(db, "s2@example.com", "sales_executive", fa.id, "Bbb Sales")
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    # Pre-load s1 with an active lead (explicit assignee).
    r = await app_client.post(
        "/leads", headers=h, json={"customer_name": "Pre", "assigned_to_id": str(s1.id)}
    )
    assert r.status_code == 201, r.text
    # A franchisee-created lead with no condition → least-loaded sales exec: s2 (0),
    # not s1 (1 active).
    r = await app_client.post("/leads", headers=h, json={"customer_name": "Auto"})
    assert r.status_code == 201
    assert r.json()["assigned_to_id"] == str(s2.id)


async def test_tiebreak_by_name(app_client, db, seed):
    fa = seed["fa"]
    await _mk_user(db, "z@example.com", "sales_executive", fa.id, "Zed Sales")
    a = await _mk_user(db, "a@example.com", "sales_executive", fa.id, "Aaron Sales")
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post("/leads", headers=h, json={"customer_name": "Auto"})
    assert r.json()["assigned_to_id"] == str(a.id)  # equal load → "Aaron" < "Zed"


async def test_sales_creator_keeps_own_lead(app_client, db, seed):
    """A sales exec creating a lead with no firing condition keeps it themselves,
    even when another sales exec is less loaded."""
    fa = seed["fa"]
    await _mk_user(db, "s1@example.com", "sales_executive", fa.id, "Aaa Sales")  # 0 load
    creator = await _mk_user(db, "creator@example.com", "sales_executive", fa.id, "Zzz Sales")
    token = await login(app_client, "creator@example.com", "Pass1234")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post("/leads", headers=h, json={"customer_name": "Mine"})
    assert r.status_code == 201
    assert r.json()["assigned_to_id"] == str(creator.id)


async def test_condition_routes_to_ho(app_client, db, seed):
    fa = seed["fa"]
    await _mk_user(db, "s@example.com", "sales_executive", fa.id, "Sales")
    ho = await _mk_user(db, "ho@example.com", "ho_executive", None, "HO Exec")
    pt = await _mk_conditioned_type(db)
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post(
        "/leads", headers=h, json={"customer_name": "Big", "requirements": [_req(pt.id, Capacity=25)]}
    )
    assert r.status_code == 201
    assert r.json()["assigned_to_id"] == str(ho.id)


async def test_condition_overrides_sales_creator(app_client, db, seed):
    """A firing condition wins over the sales-creator-keeps-own rule."""
    fa = seed["fa"]
    ho = await _mk_user(db, "ho@example.com", "ho_executive", None, "HO Exec")
    await _mk_user(db, "creator@example.com", "sales_executive", fa.id, "Sales Creator")
    pt = await _mk_conditioned_type(db)
    token = await login(app_client, "creator@example.com", "Pass1234")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post(
        "/leads", headers=h, json={"customer_name": "Big", "requirements": [_req(pt.id, Capacity=15)]}
    )
    assert r.json()["assigned_to_id"] == str(ho.id)


async def test_condition_below_threshold_stays_franchise(app_client, db, seed):
    """Below the threshold → default sales-executive target; franchisee creator →
    least-loaded sales exec (not the HO exec)."""
    fa = seed["fa"]
    s = await _mk_user(db, "s@example.com", "sales_executive", fa.id, "Sales")
    await _mk_user(db, "ho@example.com", "ho_executive", None, "HO Exec")
    pt = await _mk_conditioned_type(db)
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post(
        "/leads", headers=h, json={"customer_name": "Small", "requirements": [_req(pt.id, Capacity=5)]}
    )
    assert r.json()["assigned_to_id"] == str(s.id)


async def test_fallback_to_franchisee(app_client, db, seed):
    # Franchise Alpha has only the franchisee (fza), no sales exec → default target
    # sales-executive with an empty pool falls back to the franchisee.
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post("/leads", headers=h, json={"customer_name": "Auto"})
    assert r.json()["assigned_to_id"] == str(seed["fza"].id)


async def test_condition_empty_ho_pool_leaves_unassigned(app_client, db, seed):
    # A condition routes to ho_executive but none exists → lead stays unassigned
    # (HO roles have no franchise fallback).
    fa = seed["fa"]
    await _mk_user(db, "s@example.com", "sales_executive", fa.id, "Sales")
    pt = await _mk_conditioned_type(db)
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post(
        "/leads", headers=h, json={"customer_name": "Big", "requirements": [_req(pt.id, Capacity=25)]}
    )
    assert r.status_code == 201
    assert r.json()["assigned_to_id"] is None


async def test_explicit_assignee_bypasses_auto(app_client, db, seed):
    fa = seed["fa"]
    await _mk_user(db, "s@example.com", "sales_executive", fa.id, "Sales")
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post(
        "/leads",
        headers=h,
        json={"customer_name": "X", "assigned_to_id": str(seed["fza"].id)},
    )
    assert r.json()["assigned_to_id"] == str(seed["fza"].id)


async def test_flag_off_disables_auto(app_client, db, seed, monkeypatch):
    from app.core.config import settings

    monkeypatch.setattr(settings, "LEAD_AUTO_ASSIGN", False)
    fa = seed["fa"]
    await _mk_user(db, "s@example.com", "sales_executive", fa.id, "Sales")
    token = await login(app_client, "fza@example.com", "FzaPass123")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.post("/leads", headers=h, json={"customer_name": "Auto"})
    assert r.json()["assigned_to_id"] is None


async def test_list_assignees_and_perm(app_client, db, seed):
    fa = seed["fa"]
    await _mk_user(db, "s@example.com", "sales_executive", fa.id, "Sales")
    # Reassign (list assignees) is now HO-executive / admin only.
    await _mk_user(db, "hoe@example.com", "ho_executive", None, "HOExec")
    token = await login(app_client, "hoe@example.com", "Pass1234")
    h = {"Authorization": f"Bearer {token}"}
    r = await app_client.get("/leads/assignees", headers=h)
    assert r.status_code == 200
    assert "Sales" in {a["full_name"] for a in r.json()}
    # Franchisee is a localized HO mirror → now holds LEAD_ASSIGN (200).
    ftok = await login(app_client, "fza@example.com", "FzaPass123")
    r = await app_client.get(
        "/leads/assignees", headers={"Authorization": f"Bearer {ftok}"}
    )
    assert r.status_code == 200
    # A sales executive does NOT hold LEAD_ASSIGN → 403.
    stok = await login(app_client, "s@example.com", "Pass1234")
    r = await app_client.get(
        "/leads/assignees", headers={"Authorization": f"Bearer {stok}"}
    )
    assert r.status_code == 403
