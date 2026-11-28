"""Application settings — the single source of truth for config.

Reads environment variables (injected by docker-compose via ``env_file:
infra/.env.backend``) and, for local development, falls back to reading the
``infra/.env.backend`` file directly. Domains, secrets and TTLs all live here.
"""

from __future__ import annotations

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        # Local dev: read from backend/.env or repo infra/.env.backend if present.
        # In Docker these files are absent and values come from the process env.
        env_file=(".env", "../infra/.env.backend"),
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    # --- App ---
    APP_ENV: str = "development"
    APP_NAME: str = "UPS4ME"
    DEBUG: bool = False
    API_V1_PREFIX: str = "/api/v1"

    # --- Domains (single source; nginx + frontend derive from these) ---
    API_DOMAIN: str = "erpapi.ups4me.com"
    FRONTEND_DOMAIN: str = "erp.ups4me.com"
    USE_HTTPS: bool = True

    # --- Security / JWT ---
    SECRET_KEY: str = "change-me-in-env"
    JWT_ALG: str = "HS256"
    ACCESS_TOKEN_TTL: int = 900  # 15 min
    DOCUMENT_LINK_TTL_DAYS: int = 7
    REFRESH_TOKEN_TTL: int = 1_209_600  # 14 days
    VERIFY_TOKEN_TTL: int = 86_400  # 24h
    SETPW_TOKEN_TTL: int = 86_400  # 24h
    RESET_TOKEN_TTL: int = 3_600  # 1h
    # Fernet key (urlsafe base64, 32 bytes) used to encrypt stored secrets (SMTP password).
    SECRET_ENCRYPTION_KEY: str = ""

    # --- Frontend paths for email links (frontend consumes the token then calls the API) ---
    FRONTEND_VERIFY_PATH: str = "/verify-email"
    FRONTEND_SETPW_PATH: str = "/set-password"
    FRONTEND_RESET_PATH: str = "/reset-password"

    # --- Database / Redis ---
    DATABASE_URL: str = "postgresql+asyncpg://ups4me:ups4me@db:5432/ups4me"
    REDIS_URL: str = "redis://redis:6379/0"

    # --- CORS (comma-separated; empty defaults to the frontend origin) ---
    BACKEND_CORS_ORIGINS: str = ""

    # --- Superadmin bootstrap ---
    SUPERADMIN_EMAIL: str = ""
    SUPERADMIN_PASSWORD: str = ""
    SUPERADMIN_NAME: str = "Super Admin"

    # --- Rate limiting ---
    LOGIN_RATE_LIMIT: int = 10  # attempts per window
    LOGIN_RATE_WINDOW: int = 300  # seconds

    # --- Leads ---
    # Auto-assign new unassigned leads to the least-loaded eligible executive.
    # Env kill-switch (LEAD_AUTO_ASSIGN=false) for ops.
    LEAD_AUTO_ASSIGN: bool = True

    @property
    def is_production(self) -> bool:
        return self.APP_ENV.strip().lower() in {"production", "prod", "staging"}

    @property
    def scheme(self) -> str:
        return "https" if self.USE_HTTPS else "http"

    @property
    def frontend_url(self) -> str:
        return f"{self.scheme}://{self.FRONTEND_DOMAIN}"

    @property
    def api_url(self) -> str:
        return f"{self.scheme}://{self.API_DOMAIN}"

    @property
    def cors_origins(self) -> list[str]:
        configured = [o.strip() for o in self.BACKEND_CORS_ORIGINS.split(",") if o.strip()]
        return configured or [self.frontend_url]


@lru_cache
def get_settings() -> Settings:
    return Settings()


settings = get_settings()
