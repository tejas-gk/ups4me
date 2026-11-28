"""Message rendering.

Bodies (and email subjects) are stored per (event, connector) as editable text with
``{{param}}`` placeholders. Rendering is a SAFE literal substitution — no Jinja/code
evaluation — so any placeholder name works (incl. hyphens, e.g. ``{{invoice-msg}}``).
Values come from the dispatch's flat params dict (event ``data`` + computed values).
WhatsApp uses an approved Meta template referenced by ``NotificationTemplate.meta``.
"""
from __future__ import annotations

import html
import re

from sqlalchemy import select

from app.models.notification import NotificationTemplate

from .events import EVENT_REGISTRY

# {{ name }} — allows letters, digits, underscore, dot and hyphen in the name.
_PARAM_RE = re.compile(r"\{\{\s*([\w.\-]+)\s*\}\}")


def render_params(text: str | None, params: dict, *, escape: bool = False) -> str:
    """Substitute every {{name}} with str(params[name]) (missing → empty). When
    ``escape`` (email/HTML bodies), param VALUES are HTML-escaped to avoid injection."""
    if not text:
        return ""

    def _repl(m: re.Match) -> str:
        val = params.get(m.group(1))
        s = "" if val is None else str(val)
        return html.escape(s) if escape else s

    return _PARAM_RE.sub(_repl, text)


async def get_template(db, event_key: str, connector: str) -> NotificationTemplate | None:
    return await db.scalar(
        select(NotificationTemplate).where(
            NotificationTemplate.event_key == event_key,
            NotificationTemplate.connector == connector,
            NotificationTemplate.is_active.is_(True),
        )
    )


async def render(db, *, event_key: str, connector: str, context: dict) -> tuple[str, str]:
    """Return (subject, body) for a channel. Falls back to the event title +
    ``context['message']`` when no active template row exists."""
    params = dict(context.get("data", {}))
    spec = EVENT_REGISTRY.get(event_key)
    escape = connector == "email"
    tmpl = await get_template(db, event_key, connector)
    if tmpl is not None:
        subject = (
            render_params(tmpl.subject, params, escape=escape)
            if tmpl.subject
            else (spec.title if spec else event_key)
        )
        return subject, render_params(tmpl.body_template, params, escape=escape)

    subject = spec.title if spec else event_key
    body = context.get("message") or (spec.description if spec else event_key)
    return subject, str(body)


def render_whatsapp(meta: dict | None, params: dict) -> list[str]:
    """Ordered WhatsApp template body variables ({{1}},{{2}}…) from meta['param_order']."""
    order = (meta or {}).get("param_order", []) or []
    return [str(params.get(name, "")) for name in order]
