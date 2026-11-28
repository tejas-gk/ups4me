from __future__ import annotations

import base64

from app.core.exceptions import ValidationError


def decode_base64_image(payload: str, max_bytes: int) -> bytes:
    if len(payload) > ((max_bytes + 2) // 3) * 4:
        raise ValidationError("Image exceeds the allowed size")
    try:
        raw = base64.b64decode(payload, validate=True)
    except Exception as exc:  # noqa: BLE001
        raise ValidationError("Invalid base64 image data") from exc
    if not raw:
        raise ValidationError("Empty image data")
    if len(raw) > max_bytes:
        raise ValidationError("Image exceeds the allowed size")
    return raw
