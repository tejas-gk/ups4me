"""HTML for transactional auth emails (self-contained, inline styles)."""

from __future__ import annotations

from app.core.config import settings

_ACCENT = "#7A5AF8"


def _wrap(title: str, intro: str, cta_label: str, cta_url: str, note: str) -> str:
    return f"""\
<!doctype html><html><body style="margin:0;background:#f6f6f7;font-family:Inter,Arial,sans-serif;">
  <div style="max-width:520px;margin:0 auto;padding:32px 16px;">
    <div style="background:#fff;border-radius:16px;padding:32px;border:1px solid #ececee;">
      <div style="font-size:20px;font-weight:700;color:{_ACCENT};margin-bottom:8px;">
        {settings.APP_NAME}
      </div>
      <h1 style="font-size:20px;color:#111;margin:16px 0 8px;">{title}</h1>
      <p style="color:#555;font-size:14px;line-height:1.6;">{intro}</p>
      <a href="{cta_url}" style="display:inline-block;margin:20px 0;padding:12px 22px;
         background:{_ACCENT};color:#fff;text-decoration:none;border-radius:10px;font-weight:600;">
        {cta_label}
      </a>
      <p style="color:#999;font-size:12px;line-height:1.6;">{note}</p>
      <p style="color:#bbb;font-size:12px;word-break:break-all;">{cta_url}</p>
    </div>
    <p style="text-align:center;color:#bbb;font-size:12px;margin-top:16px;">
      &copy; {settings.APP_NAME}
    </p>
  </div>
</body></html>"""


def set_password_email(name: str, url: str) -> tuple[str, str]:
    return (
        f"Set up your {settings.APP_NAME} account",
        _wrap(
            f"Welcome, {name}",
            f"An administrator created a {settings.APP_NAME} account for you. "
            "Click below to verify your email and set your password.",
            "Set my password",
            url,
            "This link expires in 24 hours. If you didn't expect this, ignore this email.",
        ),
    )


def verify_email(name: str, url: str) -> tuple[str, str]:
    return (
        f"Verify your {settings.APP_NAME} email",
        _wrap(
            f"Hi {name}",
            "Please confirm your email address to activate your account.",
            "Verify email",
            url,
            "This link expires in 24 hours.",
        ),
    )


def reset_password_email(name: str, url: str) -> tuple[str, str]:
    return (
        f"Reset your {settings.APP_NAME} password",
        _wrap(
            f"Hi {name}",
            "We received a request to reset your password. Click below to choose a new one.",
            "Reset password",
            url,
            "This link expires in 1 hour. If you didn't request this, ignore this email.",
        ),
    )
