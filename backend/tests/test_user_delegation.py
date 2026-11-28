"""User provisioning is SUPERADMIN-only.

Batch12b let warehouse / franchise / service managers CRUD their own slice of
roles. That delegation was withdrawn: creating users (like creating franchises
and warehouses) is an admin-level job. These tests pin the new policy — every
former delegate is refused the write, but keeps READ so their rosters still
render.
"""

from __future__ import annotations

import pytest

from tests.conftest import login

pytestmark = pytest.mark.asyncio

PW = "Pass@1234"


async def _admin(app_client):
    return await login(app_client, "admin@example.com", "AdminPass123")


async def _mk(app_client, token, email, role, franchise_id=None):
    body = {"email": email, "full_name": email, "role": role, "password": PW}
    if franchise_id is not None:
        body["franchise_id"] = str(franchise_id)
    return await app_client.post(
        "/users", headers={"Authorization": f"Bearer {token}"}, json=body
    )


def _h(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


@pytest.mark.parametrize(
    "manager_role,manager_email,target_role,franchise_scoped",
    [
        ("warehouse_manager", "wm@example.com", "warehouse_executive", False),
        ("franchise_manager", "fm@example.com", "technician", True),
        ("service_manager", "sm@example.com", "technician", True),
    ],
)
async def test_former_delegates_cannot_create_users(
    app_client, seed, manager_role, manager_email, target_role, franchise_scoped
):
    """Each role that used to staff its own slice is now refused."""
    admin = await _admin(app_client)
    fa = seed["fa"]
    resp = await _mk(
        app_client, admin, manager_email, manager_role,
        franchise_id=fa.id if franchise_scoped else None,
    )
    assert resp.status_code == 201, resp.text

    token = await login(app_client, manager_email, PW)
    created = await _mk(
        app_client, token, f"probe-{manager_role}@example.com", target_role,
        franchise_id=fa.id if franchise_scoped else None,
    )
    assert created.status_code == 403, created.text


async def test_former_delegates_keep_read_access(app_client, seed):
    """Read stays: a service manager still sees their technician bench."""
    admin = await _admin(app_client)
    fa = seed["fa"]
    assert (
        await _mk(app_client, admin, "sm2@example.com", "service_manager", franchise_id=fa.id)
    ).status_code == 201
    token = await login(app_client, "sm2@example.com", PW)
    listed = await app_client.get("/users?page_size=5", headers=_h(token))
    assert listed.status_code == 200, listed.text


async def test_admin_still_provisions_every_role(app_client, seed):
    admin = await _admin(app_client)
    fa = seed["fa"]
    for email, role, fid in (
        ("t1@example.com", "technician", fa.id),
        ("we1@example.com", "warehouse_executive", None),
        ("fm1@example.com", "franchise_manager", fa.id),
    ):
        resp = await _mk(app_client, admin, email, role, franchise_id=fid)
        assert resp.status_code == 201, (role, resp.text)


async def test_former_delegate_cannot_deactivate_a_user(app_client, seed):
    admin = await _admin(app_client)
    fa = seed["fa"]
    assert (
        await _mk(app_client, admin, "fm3@example.com", "franchise_manager", franchise_id=fa.id)
    ).status_code == 201
    victim = await _mk(app_client, admin, "tech9@example.com", "technician", franchise_id=fa.id)
    assert victim.status_code == 201, victim.text

    token = await login(app_client, "fm3@example.com", PW)
    resp = await app_client.post(
        f"/users/{victim.json()['id']}/deactivate", headers=_h(token)
    )
    assert resp.status_code == 403, resp.text
