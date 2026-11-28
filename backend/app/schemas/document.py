from __future__ import annotations

from pydantic import BaseModel


class LinkOut(BaseModel):
    """A shareable, unauthenticated URL to a rendered document PDF."""

    url: str
