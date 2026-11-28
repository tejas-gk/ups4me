"""Symmetric encryption for secrets stored at rest (e.g. SMTP password).

Uses Fernet with ``SECRET_ENCRYPTION_KEY``. If no key is configured we derive a
stable key from ``SECRET_KEY`` so local dev works out of the box — production
must set a dedicated ``SECRET_ENCRYPTION_KEY``.
"""

from __future__ import annotations

import base64
import hashlib
from functools import lru_cache

from cryptography.fernet import Fernet, InvalidToken

from app.core.config import settings


@lru_cache
def _fernet() -> Fernet:
    key = settings.SECRET_ENCRYPTION_KEY
    if not key:
        if settings.is_production:
            raise RuntimeError("SECRET_ENCRYPTION_KEY must be set in production")
        # Derive a valid 32-byte urlsafe key from SECRET_KEY (dev fallback).
        digest = hashlib.sha256(settings.SECRET_KEY.encode()).digest()
        key = base64.urlsafe_b64encode(digest).decode()
    return Fernet(key.encode() if isinstance(key, str) else key)


def encrypt_secret(plaintext: str) -> str:
    return _fernet().encrypt(plaintext.encode()).decode()


def decrypt_secret(ciphertext: str) -> str:
    try:
        return _fernet().decrypt(ciphertext.encode()).decode()
    except InvalidToken as exc:  # pragma: no cover
        raise ValueError("Could not decrypt stored secret") from exc


def generate_key() -> str:
    """Helper to mint a new Fernet key (for ops / env setup)."""
    return Fernet.generate_key().decode()
