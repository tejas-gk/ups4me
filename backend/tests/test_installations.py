from __future__ import annotations

import pytest

from tests.conftest import login

pytestmark = pytest.mark.asyncio


async def _mk_technician(app_client, admin, email, franchise_id, password="TechPass123"):
    # Only admin holds user:create.
    r = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": email,
            "full_name": email,
            "role": "technician",
            "franchise_id": str(franchise_id),
            "password": password,
        },
    )
    assert r.status_code == 201, r.text
    return r.json()["id"]


async def _mk_service_manager(app_client, admin, email, franchise_id, password="SmPass12345"):
    # Installations are scheduled by the franchise's service manager
    # (Franchise Manager -> Service Manager -> Technician).
    r = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": email,
            "full_name": email,
            "role": "service_manager",
            "franchise_id": str(franchise_id),
            "password": password,
        },
    )
    assert r.status_code == 201, r.text
    return await login(app_client, email, password)


async def _mk_customer(app_client, actor, franchise_id, name="Acme Corp"):
    # Operational setup runs as a franchise manager (customer:manage), not admin.
    r = await app_client.post(
        "/customers",
        headers={"Authorization": f"Bearer {actor}"},
        json={"name": name, "franchise_id": str(franchise_id), "site_address": "1 Test St"},
    )
    assert r.status_code == 201, r.text
    return r.json()["id"]


async def _mk_job(app_client, actor, customer_id, technician_id):
    # install:schedule — the service manager, not admin / franchise manager.
    r = await app_client.post(
        "/installations",
        headers={"Authorization": f"Bearer {actor}"},
        json={
            "customer_id": customer_id,
            "technician_id": technician_id,
            "invoice_number": "INV-1",
        },
    )
    assert r.status_code == 201, r.text
    return r.json()["id"]


async def test_technician_sees_only_own_jobs(app_client, seed):
    # Two technicians in the SAME franchise: the own-filter (not just franchise
    # scoping) must hide a same-franchise colleague's job.
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    fza = await login(app_client, "fza@example.com", "FzaPass123")
    tech_a = await _mk_technician(app_client, admin, "techa@example.com", seed["fa"].id)
    tech_b = await _mk_technician(app_client, admin, "techb@example.com", seed["fa"].id)
    sma = await _mk_service_manager(app_client, admin, "sma@example.com", seed["fa"].id)
    cust_a = await _mk_customer(app_client, fza, seed["fa"].id)
    job1 = await _mk_job(app_client, sma, cust_a, tech_a)
    job2 = await _mk_job(app_client, sma, cust_a, tech_a)
    await _mk_job(app_client, sma, cust_a, tech_b)  # colleague's job, same franchise

    token = await login(app_client, "techa@example.com", "TechPass123")
    resp = await app_client.get("/installations", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    ids = {j["id"] for j in resp.json()["items"]}
    assert ids == {job1, job2}


async def test_technician_cannot_read_colleague_or_cross_franchise_job(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    fza = await login(app_client, "fza@example.com", "FzaPass123")
    fzb = await login(app_client, "fzb@example.com", "FzbPass123")
    await _mk_technician(app_client, admin, "techa@example.com", seed["fa"].id)
    tech_b = await _mk_technician(app_client, admin, "techb@example.com", seed["fa"].id)
    tech_c = await _mk_technician(app_client, admin, "techc@example.com", seed["fb"].id)
    cust_a = await _mk_customer(app_client, fza, seed["fa"].id)
    cust_b = await _mk_customer(app_client, fzb, seed["fb"].id)
    sma = await _mk_service_manager(app_client, admin, "sma@example.com", seed["fa"].id)
    smb = await _mk_service_manager(app_client, admin, "smb@example.com", seed["fb"].id)
    colleague_job = await _mk_job(app_client, sma, cust_a, tech_b)  # same franchise
    cross_job = await _mk_job(app_client, smb, cust_b, tech_c)  # other franchise

    token = await login(app_client, "techa@example.com", "TechPass123")
    # Same-franchise colleague's job: 404 (don't leak within the franchise).
    r1 = await app_client.get(
        f"/installations/{colleague_job}", headers={"Authorization": f"Bearer {token}"}
    )
    assert r1.status_code == 404
    # Cross-franchise job: 403 (franchise scoping guard).
    r2 = await app_client.get(
        f"/installations/{cross_job}", headers={"Authorization": f"Bearer {token}"}
    )
    assert r2.status_code == 403


async def test_technician_starts_own_job_and_invalid_transition_409(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    fza = await login(app_client, "fza@example.com", "FzaPass123")
    tech_a = await _mk_technician(app_client, admin, "techa@example.com", seed["fa"].id)
    sma = await _mk_service_manager(app_client, admin, "sma@example.com", seed["fa"].id)
    cust_a = await _mk_customer(app_client, fza, seed["fa"].id)
    job1 = await _mk_job(app_client, sma, cust_a, tech_a)

    token = await login(app_client, "techa@example.com", "TechPass123")
    started = await app_client.post(
        f"/installations/{job1}/start", headers={"Authorization": f"Bearer {token}"}
    )
    assert started.status_code == 200, started.text
    assert started.json()["status"] == "in_progress"

    # in_progress -> in_progress is not an allowed transition
    again = await app_client.post(
        f"/installations/{job1}/start", headers={"Authorization": f"Bearer {token}"}
    )
    assert again.status_code == 409


async def test_technician_cannot_create_or_assign(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    fza = await login(app_client, "fza@example.com", "FzaPass123")
    await _mk_technician(app_client, admin, "techa@example.com", seed["fa"].id)
    cust_a = await _mk_customer(app_client, fza, seed["fa"].id)

    token = await login(app_client, "techa@example.com", "TechPass123")
    resp = await app_client.post(
        "/installations",
        headers={"Authorization": f"Bearer {token}"},
        json={"customer_id": cust_a},
    )
    assert resp.status_code == 403


async def test_franchise_manager_cannot_assign_technicians(app_client, seed):
    # UAT E4: Franchise Manager -> Service Manager -> Technician. The branch
    # manager can't schedule an installation / pick a technician themselves.
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    fza = await login(app_client, "fza@example.com", "FzaPass123")
    tech_a = await _mk_technician(app_client, admin, "techa@example.com", seed["fa"].id)
    cust_a = await _mk_customer(app_client, fza, seed["fa"].id)
    r = await app_client.post(
        "/installations",
        headers={"Authorization": f"Bearer {fza}"},
        json={"customer_id": cust_a, "technician_id": tech_a, "invoice_number": "INV-1"},
    )
    assert r.status_code == 403
    # ...while their service manager can.
    sma = await _mk_service_manager(app_client, admin, "sma@example.com", seed["fa"].id)
    await _mk_job(app_client, sma, cust_a, tech_a)
