"""Batch12 backend: role rename/scope, admin lockdown, customer-support optional
scope + view-only, and the support-case transfer flow with the franchise indicator."""

from __future__ import annotations

import pytest

from tests.conftest import login

pytestmark = pytest.mark.asyncio


async def _admin(app_client):
    return await login(app_client, "admin@example.com", "AdminPass123")


async def _mk_user(app_client, admin, email, role, franchise_id=None, password="Pass@1234"):
    body = {"email": email, "full_name": email, "role": role, "password": password}
    if franchise_id is not None:
        body["franchise_id"] = str(franchise_id)
    return await app_client.post(
        "/users", headers={"Authorization": f"Bearer {admin}"}, json=body
    )


async def test_customer_support_optional_scope(app_client, seed):
    admin = await _admin(app_client)
    # HO customer support (unbound = all franchises) is allowed.
    r1 = await _mk_user(app_client, admin, "ho.cs@example.com", "customer_support")
    assert r1.status_code == 201, r1.text
    # Franchise-bound customer support is allowed.
    r2 = await _mk_user(app_client, admin, "a.cs@example.com", "customer_support", seed["fa"].id)
    assert r2.status_code == 201, r2.text
    r3 = await _mk_user(app_client, admin, "unbound.tech@example.com", "technician")
    assert r3.status_code == 201, r3.text


async def test_admin_locked_to_administration(app_client, seed):
    admin = await _admin(app_client)
    h = {"Authorization": f"Bearer {admin}"}
    # Administration still works: listing users.
    assert (await app_client.get("/users", headers=h)).status_code == 200
    # Operational surfaces are now forbidden for admin.
    rc = await app_client.post(
        "/customers", headers=h,
        json={"name": "X", "franchise_id": str(seed["fa"].id), "site_address": "1 St"},
    )
    assert rc.status_code == 403, rc.text
    rl = await app_client.post("/leads", headers=h, json={"customer_name": "Y"})
    assert rl.status_code == 403, rl.text


async def test_support_case_transfer_flow(app_client, seed):
    admin = await _admin(app_client)
    # HO support (unbound) + a franchise-A support + a franchise-B support.
    await _mk_user(app_client, admin, "ho.cs@example.com", "customer_support")
    ra = await _mk_user(app_client, admin, "a.cs@example.com", "customer_support", seed["fa"].id)
    await _mk_user(app_client, admin, "b.cs@example.com", "customer_support", seed["fb"].id)
    cs_a_id = ra.json()["id"]

    ho = await login(app_client, "ho.cs@example.com", "Pass@1234")
    hoh = {"Authorization": f"Bearer {ho}"}
    # HO CS transfers a case to franchise A's support.
    created = await app_client.post(
        "/support-cases", headers=hoh,
        json={
            "franchise_id": str(seed["fa"].id),
            "subject": "Noisy UPS",
            "details": "Customer reports a humming sound.",
            "assigned_to_id": cs_a_id,
        },
    )
    assert created.status_code == 201, created.text
    case = created.json()
    assert case["case_number"].startswith("SC-")
    assert case["assigned_to_id"] == cs_a_id
    assert case["status"] == "open"

    # HO CS is all-franchises → the row carries the franchise indicator.
    lst = await app_client.get("/support-cases", headers=hoh)
    assert lst.status_code == 200
    row = lst.json()["items"][0]
    assert row["franchise_name"] == "Alpha"

    # Franchise-A support sees it; franchise-B support does not (franchise scoping).
    a = await login(app_client, "a.cs@example.com", "Pass@1234")
    ra_list = await app_client.get("/support-cases", headers={"Authorization": f"Bearer {a}"})
    assert {c["id"] for c in ra_list.json()["items"]} == {case["id"]}
    b = await login(app_client, "b.cs@example.com", "Pass@1234")
    rb_list = await app_client.get("/support-cases", headers={"Authorization": f"Bearer {b}"})
    assert rb_list.json()["items"] == []

    # Admin has no support-case access at all.
    assert (await app_client.get("/support-cases", headers={"Authorization": f"Bearer {admin}"})).status_code == 403


async def test_customer_support_is_view_only_on_customers(app_client, seed):
    admin = await _admin(app_client)
    await _mk_user(app_client, admin, "a.cs@example.com", "customer_support", seed["fa"].id)
    cs = await login(app_client, "a.cs@example.com", "Pass@1234")
    h = {"Authorization": f"Bearer {cs}"}
    # Can read customers, cannot create them (customer:manage was removed).
    assert (await app_client.get("/customers", headers=h)).status_code == 200
    r = await app_client.post(
        "/customers", headers=h,
        json={"name": "Z", "franchise_id": str(seed["fa"].id), "site_address": "1 St"},
    )
    assert r.status_code == 403, r.text
