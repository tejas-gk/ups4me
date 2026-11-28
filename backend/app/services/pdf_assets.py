"""Shared PDF assets — the UPS4ME logo as a reportlab flowable for document headers.

Loaded from the same ``assets`` dir the invoice fonts use (see
``invoice_service._ensure_fonts``), so every generator can prepend a modest,
aspect-ratio-preserving logo to its header."""

from __future__ import annotations

from pathlib import Path

from reportlab.platypus import Image

_LOGO = Path(__file__).resolve().parent.parent / "assets" / "ups4me-logo.png"

# Native logo dimensions (px): 242 x 100 -> aspect ratio 2.42 : 1.
_LOGO_W = 242
_LOGO_H = 100


def logo_flowable(width: float = 100):
    """UPS4ME logo as a reportlab ``Image``, or ``None`` if the asset is missing.

    Preserves the native aspect ratio (242x100). ``width`` is in points."""
    if not _LOGO.exists():
        return None
    return Image(str(_LOGO), width=width, height=width * (_LOGO_H / _LOGO_W))
