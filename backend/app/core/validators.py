"""Reusable field validators for the formats that recur across the API.

Every message names the expected shape AND gives an example, because the default
Pydantic/regex error ("String should match pattern '^[0-9]{2}[A-Z]{5}...'") tells a
user nothing about what to type. Values are normalised too (trimmed, upper-cased,
inner spaces removed) so "  22aaaaa0000a1z5 " is accepted rather than rejected on a
technicality.

Use the `*Opt` aliases for optional fields: blank input becomes None instead of
failing validation, so clearing a field keeps working.
"""

from __future__ import annotations

import re
from typing import Annotated, Callable

from pydantic import BeforeValidator

# --- Patterns ----------------------------------------------------------------
_GSTIN_RE = re.compile(r"^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$")
_PAN_RE = re.compile(r"^[A-Z]{5}[0-9]{4}[A-Z]$")
_IFSC_RE = re.compile(r"^[A-Z]{4}0[A-Z0-9]{6}$")
_HSN_RE = re.compile(r"^[0-9]{4,8}$")
_PINCODE_RE = re.compile(r"^[1-9][0-9]{5}$")
_ALNUM_RE = re.compile(r"^[A-Za-z0-9]+$")
# A 10-digit Indian mobile, or an international +<country><number>.
_MOBILE_IN_RE = re.compile(r"^[6-9][0-9]{9}$")
_INTL_RE = re.compile(r"^\+[1-9][0-9]{7,14}$")

GSTIN_HELP = (
    "GSTIN must be 15 characters — 2-digit state code, 5 letters, 4 digits, "
    "1 letter, 1 letter or digit, 'Z', then 1 letter or digit. Example: 22AAAAA0000A1Z5"
)
PAN_HELP = "PAN must be 10 characters — 5 letters, 4 digits, then 1 letter. Example: ABCDE1234F"
IFSC_HELP = (
    "IFSC must be 11 characters — 4 letters, a '0', then 6 letters or digits. "
    "Example: HDFC0001234"
)
HSN_HELP = "HSN/SAC must be 4 to 8 digits. Example: 8504"
PINCODE_HELP = "PIN code must be 6 digits and cannot start with 0. Example: 600001"
PHONE_HELP = (
    "Enter a 10-digit mobile number starting 6-9 (example: 9876543210), "
    "or an international number with its country code (example: +14155550123)"
)


def _squash(value: object) -> str:
    """Trim, upper-case and drop inner spaces/hyphens — how people actually type codes."""
    return re.sub(r"[\s-]", "", str(value)).upper()


def _optional(fn: Callable[[object], str]) -> Callable[[object], str | None]:
    """Let an optional field be cleared: None/blank passes through as None."""

    def inner(value: object) -> str | None:
        if value is None:
            return None
        if isinstance(value, str) and not value.strip():
            return None
        return fn(value)

    return inner


def validate_gstin(value: object) -> str:
    s = _squash(value)
    if not _GSTIN_RE.fullmatch(s):
        raise ValueError(GSTIN_HELP)
    return s


def validate_pan(value: object) -> str:
    s = _squash(value)
    if not _PAN_RE.fullmatch(s):
        raise ValueError(PAN_HELP)
    return s


def validate_ifsc(value: object) -> str:
    s = _squash(value)
    if not _IFSC_RE.fullmatch(s):
        raise ValueError(IFSC_HELP)
    return s


def validate_hsn(value: object) -> str:
    s = _squash(value)
    if not _HSN_RE.fullmatch(s):
        raise ValueError(HSN_HELP)
    return s


def validate_pincode(value: object) -> str:
    s = _squash(value)
    if not _PINCODE_RE.fullmatch(s):
        raise ValueError(PINCODE_HELP)
    return s


def validate_phone(value: object) -> str:
    """Accepts a 10-digit Indian mobile (with or without +91 / leading 0) or any
    international +<country><number>. Stored normalised: 10 digits, or E.164."""
    raw = re.sub(r"[\s()-]", "", str(value))
    if raw.startswith("+91"):
        raw = raw[3:]
    elif raw.startswith("0091"):
        raw = raw[4:]
    elif raw.startswith("91") and len(raw) == 12:
        raw = raw[2:]
    elif raw.startswith("0") and len(raw) == 11:
        raw = raw[1:]
    if _MOBILE_IN_RE.fullmatch(raw):
        return raw
    intl = re.sub(r"[\s()-]", "", str(value))
    if _INTL_RE.fullmatch(intl):
        return intl
    raise ValueError(PHONE_HELP)


def validate_code(label: str, *, max_length: int) -> Callable[[object], str]:
    """A short alphanumeric identifier (franchise code, product-type prefix)."""

    def inner(value: object) -> str:
        s = _squash(value)
        if not _ALNUM_RE.fullmatch(s):
            raise ValueError(f"{label} may use only letters and numbers — no spaces or symbols")
        if len(s) > max_length:
            raise ValueError(f"{label} must be at most {max_length} characters")
        return s

    return inner


# --- Annotated aliases (use these in schemas) --------------------------------
Gstin = Annotated[str, BeforeValidator(validate_gstin)]
GstinOpt = Annotated[str | None, BeforeValidator(_optional(validate_gstin))]
PanOpt = Annotated[str | None, BeforeValidator(_optional(validate_pan))]
IfscOpt = Annotated[str | None, BeforeValidator(_optional(validate_ifsc))]
HsnOpt = Annotated[str | None, BeforeValidator(_optional(validate_hsn))]
PincodeOpt = Annotated[str | None, BeforeValidator(_optional(validate_pincode))]
PhoneOpt = Annotated[str | None, BeforeValidator(_optional(validate_phone))]
