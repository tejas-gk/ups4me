from __future__ import annotations

import uuid
from datetime import UTC, datetime, timedelta

import pytest

from app.models.document_token import DocumentType
from app.services import document_service, token_store
from tests.conftest import login

pytestmark = pytest.mark.asyncio


async def test_login_and_me(app_client, seed):
    token = await login(app_client, "admin@example.com", "AdminPass123")
    resp = await app_client.get("/auth/me", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert resp.json()["role"] == "admin"


async def test_login_wrong_password(app_client, seed):
    resp = await app_client.post(
        "/auth/login", json={"email": "admin@example.com", "password": "nope"}
    )
    assert resp.status_code == 401


async def test_login_unknown_email_is_generic(app_client, seed):
    resp = await app_client.post(
        "/auth/login", json={"email": "ghost@example.com", "password": "whatever12"}
    )
    assert resp.status_code == 401
    assert resp.json()["error"]["message"] == "Invalid email or password"


async def test_create_user_no_password_then_set_password(app_client, seed, db):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    resp = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "new@example.com",
            "full_name": "New User",
            "role": "ho_executive",
        },
    )
    assert resp.status_code == 201, resp.text
    user_id = resp.json()["id"]
    assert resp.json()["is_verified"] is False

    # No-password login is rejected with a specific code.
    bad = await app_client.post(
        "/auth/login", json={"email": "new@example.com", "password": "anything123"}
    )
    assert bad.status_code == 401
    assert bad.json()["error"]["code"] == "password_not_set"

    # Set password via a minted one-time token.
    tok = await token_store.create_one_time_token(token_store.PURPOSE_SETPW, user_id)
    setpw = await app_client.post(
        "/auth/set-password", json={"token": tok, "new_password": "BrandNew123"}
    )
    assert setpw.status_code == 200
    # Now login works.
    ok = await app_client.post(
        "/auth/login", json={"email": "new@example.com", "password": "BrandNew123"}
    )
    assert ok.status_code == 200


async def test_refresh_rotation_and_reuse_detection(app_client, seed):
    resp = await app_client.post(
        "/auth/login", json={"email": "admin@example.com", "password": "AdminPass123"}
    )
    refresh = resp.json()["refresh_token"]
    # First rotation works.
    r1 = await app_client.post("/auth/refresh", json={"refresh_token": refresh})
    assert r1.status_code == 200
    # Reusing the old (rotated) token is rejected.
    r2 = await app_client.post("/auth/refresh", json={"refresh_token": refresh})
    assert r2.status_code == 401
    # And the family is revoked -> the new token no longer works either.
    r3 = await app_client.post(
        "/auth/refresh", json={"refresh_token": r1.json()["refresh_token"]}
    )
    assert r3.status_code == 401


async def test_admin_set_password_user_is_verified(app_client, seed):
    admin = await login(app_client, "admin@example.com", "AdminPass123")
    resp = await app_client.post(
        "/users",
        headers={"Authorization": f"Bearer {admin}"},
        json={
            "email": "withpw@example.com",
            "full_name": "Has Password",
            "role": "finance",
            "password": "InitialPass123",
        },
    )
    assert resp.status_code == 201
    assert resp.json()["is_verified"] is True
    # Can log in directly, no email verification required.
    ok = await app_client.post(
        "/auth/login", json={"email": "withpw@example.com", "password": "InitialPass123"}
    )
    assert ok.status_code == 200


async def test_forgot_password_no_enumeration(app_client, seed):
    resp = await app_client.post(
        "/auth/forgot-password", json={"email": "ghost@example.com"}
    )
    assert resp.status_code == 200  # same response whether or not user exists


async def test_logout_revokes_access_token(app_client, seed):
    login_resp = await app_client.post(
        "/auth/login", json={"email": "admin@example.com", "password": "AdminPass123"}
    )
    access = login_resp.json()["access_token"]
    refresh = login_resp.json()["refresh_token"]
    out = await app_client.post("/auth/logout", json={"refresh_token": refresh})
    assert out.status_code == 200
    me = await app_client.get("/auth/me", headers={"Authorization": f"Bearer {access}"})
    assert me.status_code == 401


async def test_forgot_password_is_rate_limited(app_client, seed):
    statuses = []
    for _ in range(6):
        resp = await app_client.post(
            "/auth/forgot-password", json={"email": "flood@example.com"}
        )
        statuses.append(resp.status_code)
    assert statuses == [200, 200, 200, 200, 200, 429]


async def test_document_link_expiry_and_revoke(db):
    tok = await document_service.mint(db, DocumentType.QUOTATION.value, uuid.uuid4())
    assert await document_service.resolve(db, tok.token) is not None
    await document_service.revoke(db, tok.token)
    assert await document_service.resolve(db, tok.token) is None

    fresh = await document_service.mint(db, DocumentType.QUOTATION.value, uuid.uuid4())
    fresh.expires_at = datetime.now(UTC) - timedelta(seconds=1)
    await db.commit()
    assert await document_service.resolve(db, fresh.token) is None
