"""Resolve the CUSTOMER contact for a consumer/customer-targeted notification.

Consumer events carry the customer in ``context["data"]`` — either an explicit
``phone``/``email``/``customer_name`` or a ``customer_id`` to look up.
"""
from __future__ import annotations

import uuid
from dataclasses import dataclass

from sqlalchemy.ext.asyncio import AsyncSession

from app.models.customer import Customer


@dataclass
class CustomerContact:
    name: str | None
    phone: str | None
    email: str | None


async def resolve(db: AsyncSession, data: dict) -> CustomerContact | None:
    """Return the customer's contact, or None if neither phone nor email is known."""
    phone = data.get("phone")
    email = data.get("email")
    name = data.get("customer_name")
    cid = data.get("customer_id")
    if cid:
        try:
            cust = await db.get(Customer, uuid.UUID(str(cid)))
        except (ValueError, TypeError):
            cust = None
        if cust is not None:
            name = name or cust.name
            phone = phone or cust.phone
            email = email or cust.email
    if not (phone or email):
        return None
    return CustomerContact(name=name, phone=phone, email=email)
