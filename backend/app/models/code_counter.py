from __future__ import annotations

from sqlalchemy import Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class CodeCounter(Base):
    """A concurrency-safe monotonic counter per (scope_key).

    Replaces the old, race-prone ``count()+1`` numbering. Each display-code
    scope — e.g. ``"order:KOL"`` (per-franchise), ``"vendor"`` (HO/global) or
    ``"product:UPS"`` (per product-type prefix) — owns one row. Allocation is an
    atomic Postgres upsert-returning (see ``app.services.code_service``), so it is
    safe under concurrent creates and immune to the delete-then-collide bug the
    old scheme had after a franchise purge.
    """

    __tablename__ = "code_counters"

    scope_key: Mapped[str] = mapped_column(String(80), primary_key=True)
    next_value: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
