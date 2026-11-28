from __future__ import annotations

import pytest

from tests.conftest import login

pytestmark = pytest.mark.asyncio


async def test_franchisee_sees_only_own_franchise_users(app_client, seed):
    # Admin creates a sales user in each franchise.
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    for email, fid in [
        ("s_alpha@example.com", seed["fa"].id),
        ("s_beta@example.com", seed["fb"].id),
    ]:
        r = await app_client.post(
            "/users",
            headers={"Authorization": f"Bearer {admin}"},
            json={
                "email": email,
                "full_name": email,
                "role": "sales_executive",
                "franchise_id": str(fid),
            },
        )
        assert r.status_code == 201, r.text

    # Franchisee Alpha lists users -> only Alpha-franchise users.
    fza = await login(app_client, "fza@example.com", "FzaPass123")
    resp = await app_client.get("/users", headers={"Authorization": f"Bearer {fza}"})
    assert resp.status_code == 200
    franchise_ids = {u["franchise_id"] for u in resp.json()["items"]}
    assert franchise_ids == {str(seed["fa"].id)}


async def test_franchisee_cannot_read_other_franchise_user_by_id(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    r = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "beta_user@example.com",
            "full_name": "Beta User",
            "role": "technician",
            "franchise_id": str(seed["fb"].id),
        },
    )
    beta_user_id = r.json()["id"]

    fza = await login(app_client, "fza@example.com", "FzaPass123")
    # IDOR attempt: Alpha franchisee fetching a Beta user by id -> forbidden.
    resp = await app_client.get(
        f"/users/{beta_user_id}", headers={"Authorization": f"Bearer {fza}"}
    )
    assert resp.status_code == 403


async def test_ho_role_with_franchise_id_allowed(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    resp = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "ho.fa@example.com",
            "full_name": "HO FA",
            "role": "ho_executive",
            "franchise_id": str(seed["fa"].id),
        },
    )
    assert resp.status_code == 201, resp.text
    assert resp.json()["franchise_id"] == str(seed["fa"].id)


async def test_finance_can_be_unbound_or_franchise_scoped(app_client, seed):
    """Finance may be HO-wide or scoped to one franchise."""
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    # Unbound finance (Head Office) — franchise_id omitted.
    r1 = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={"email": "fin.ho@example.com", "full_name": "Fin HO", "role": "finance"},
    )
    assert r1.status_code == 201, r1.text
    assert r1.json()["franchise_id"] is None
    # Franchise-scoped finance — franchise_id provided.
    r2 = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "fin.fa@example.com", "full_name": "Fin FA",
            "role": "finance", "franchise_id": str(seed["fa"].id),
        },
    )
    assert r2.status_code == 201, r2.text
    assert r2.json()["franchise_id"] == str(seed["fa"].id)


async def test_franchise_role_without_franchise_allowed(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    resp = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "tech.ho@example.com",
            "full_name": "Tech HO",
            "role": "technician",
        },
    )
    assert resp.status_code == 201, resp.text
    assert resp.json()["franchise_id"] is None


async def test_sales_role_forbidden_from_user_admin(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "sales@example.com",
            "full_name": "Sales",
            "role": "sales_executive",
            "franchise_id": str(seed["fa"].id),
            "password": "SalesPass123",
        },
    )
    sales = await login(app_client, "sales@example.com", "SalesPass123")
    resp = await app_client.get("/users", headers={"Authorization": f"Bearer {sales}"})
    assert resp.status_code == 403
