from __future__ import annotations

import pytest

from tests.conftest import login

pytestmark = pytest.mark.asyncio


def _h(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


async def _make_target(app_client, admin: str, email: str, franchise_id) -> str:
    resp = await app_client.post(
        "/users",
        headers=_h(admin),
        json={
            "email": email,
            "full_name": email,
            "role": "technician",
            "password": "Pass@1234",
            "franchise_id": str(franchise_id),
        },
    )
    assert resp.status_code == 201, resp.text
    return resp.json()["id"]


async def test_admin_can_delete_any_user(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    target_id = await _make_target(app_client, admin, "doomed@example.com", seed["fb"].id)

    resp = await app_client.delete(f"/users/{target_id}", headers=_h(admin))
    assert resp.status_code == 200, resp.text
    assert resp.json() == {"message": "User deleted"}

    gone = await app_client.get(f"/users/{target_id}", headers=_h(admin))
    assert gone.status_code == 404


async def test_non_admin_cannot_delete_user(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    target_id = await _make_target(app_client, admin, "victim@example.com", seed["fa"].id)
    manager = await login(app_client, "fza@example.com", "FzaPass123")

    resp = await app_client.delete(f"/users/{target_id}", headers=_h(manager))
    assert resp.status_code == 403


async def test_admin_cannot_delete_self(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")

    resp = await app_client.delete(f"/users/{seed['admin'].id}", headers=_h(admin))
    assert resp.status_code == 403
