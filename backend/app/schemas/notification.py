from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, model_validator


# --- In-app notifications (self) ---
class NotificationOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    event_key: str
    category: str
    title: str
    body: str | None
    data: dict
    is_read: bool
    read_at: datetime | None
    created_at: datetime
    # Canonical click-through target (clients map the type to their own route).
    target_type: str | None = None
    target_id: str | None = None

    @model_validator(mode="after")
    def _derive_target(self):
        if self.target_type is None and self.target_id is None:
            from app.services.notification.target import compute_target

            self.target_type, self.target_id = compute_target(self.category, self.data)
        return self


class UnreadCount(BaseModel):
    count: int


# --- Events catalog ---
class EventParamOut(BaseModel):
    name: str
    description: str


class EventOut(BaseModel):
    key: str
    source_module: str
    title: str
    description: str
    default_connectors: list[str]
    scope: str = "internal"
    # Placeholder params available in this event's message templates.
    params: list[EventParamOut] = []
    # The document (DocumentType value) attached/linked for this event, if any.
    document: str | None = None


# --- SMTP config ---
class SmtpConfigIn(BaseModel):
    host: str
    port: int = 587
    username: str | None = None
    password: str | None = None  # write-only; omit to keep existing
    from_email: str
    from_name: str = "UPS4ME"
    use_tls: bool = False
    start_tls: bool = True
    is_active: bool = True


class SmtpConfigOut(BaseModel):
    host: str | None = None
    port: int | None = None
    username: str | None = None
    from_email: str | None = None
    from_name: str | None = None
    use_tls: bool = False
    start_tls: bool = True
    is_active: bool = False
    password_set: bool = False


class SmtpTestRequest(BaseModel):
    to: str


# --- WhatsApp Business (front-shell config; not dispatched until wired) ---
class WhatsAppConfigIn(BaseModel):
    app_id: str | None = None            # Meta/Facebook App ID
    business_account_id: str | None = None  # WhatsApp Business Account (WABA) ID
    phone_number_id: str | None = None
    access_token: str | None = None      # write-only; omit to keep existing
    app_secret: str | None = None        # write-only; omit to keep existing
    verify_token: str | None = None      # webhook verify token
    is_active: bool = False


class WhatsAppConfigOut(BaseModel):
    app_id: str | None = None
    business_account_id: str | None = None
    phone_number_id: str | None = None
    verify_token: str | None = None
    is_active: bool = False
    access_token_set: bool = False
    app_secret_set: bool = False


_VALID_CHANNELS = {"email", "in_app", "whatsapp"}


# --- Routing rules (one rule fans out to multiple channels) ---
class RoutingRuleIn(BaseModel):
    event_key: str
    channels: list[str] = Field(min_length=1)
    target_type: str = Field(pattern="^(all|role|user|customer)$")
    target_role: str | None = None
    target_user_id: uuid.UUID | None = None
    is_enabled: bool = True

    @model_validator(mode="after")
    def _check_channels(self):
        bad = [c for c in self.channels if c not in _VALID_CHANNELS]
        if bad:
            raise ValueError(f"invalid channel(s): {bad}")
        return self


class RoutingRuleOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    event_key: str
    channels: list[str]
    target_type: str
    target_role: str | None
    target_user_id: uuid.UUID | None
    is_enabled: bool


# --- Templates (in_app/email = subject+body; whatsapp = meta template config) ---
class TemplateIn(BaseModel):
    event_key: str
    connector: str = Field(pattern="^(email|in_app|whatsapp)$")
    locale: str = "en"
    subject: str | None = None
    body_template: str
    meta: dict | None = None
    is_active: bool = True


class TemplateOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: uuid.UUID
    event_key: str
    connector: str
    locale: str
    subject: str | None
    body_template: str
    meta: dict | None = None
    is_default: bool = True
    is_active: bool


# --- Document share (staff shares a doc with the customer) ---
class ShareRequest(BaseModel):
    channels: list[str] = Field(min_length=1)

    @model_validator(mode="after")
    def _check_channels(self):
        bad = [c for c in self.channels if c not in {"whatsapp", "email"}]
        if bad:
            raise ValueError(f"invalid share channel(s): {bad}")
        return self


class ShareChannelResult(BaseModel):
    channel: str
    ok: bool
    detail: str | None = None


class ShareResult(BaseModel):
    results: list[ShareChannelResult]
