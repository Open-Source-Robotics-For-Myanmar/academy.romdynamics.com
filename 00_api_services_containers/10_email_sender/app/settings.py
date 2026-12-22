"""Email SMTP settings stored in the private admin MongoDB."""

from __future__ import annotations

import os
from typing import Any

from pymongo.errors import DuplicateKeyError

from db import get_db

SETTINGS_COLLECTION = "email_settings"
SETTINGS_ID = "smtp"


def admin_db():
    return get_db(env="ADMIN_DATABASE_URL")


def default_settings() -> dict[str, Any]:
    try:
        port = int(os.getenv("EMAIL_SMTP_PORT", "587") or 587)
    except ValueError:
        port = 587
    try:
        timeout = int(os.getenv("EMAIL_TIMEOUT_SECONDS", "15") or 15)
    except ValueError:
        timeout = 15
    security = (os.getenv("EMAIL_SMTP_SECURITY", "starttls") or "starttls").strip().lower()
    if security not in ("starttls", "ssl", "none"):
        security = "starttls"
    return {
        "_id": SETTINGS_ID,
        "host": os.getenv("EMAIL_SMTP_HOST", "").strip(),
        "port": port,
        "security": security,
        "username": os.getenv("EMAIL_SMTP_USERNAME", "academy@romdynamics.com").strip(),
        "password": os.getenv("EMAIL_SMTP_PASSWORD", ""),
        "from_email": os.getenv("EMAIL_FROM_EMAIL", "academy@romdynamics.com").strip(),
        "from_name": os.getenv("EMAIL_FROM_NAME", "ROM Dynamics Academy").strip(),
        "reply_to": os.getenv("EMAIL_REPLY_TO", "").strip(),
        "timeout_seconds": timeout,
        "updated_at": None,
        "updated_by": None,
    }


def ensure_settings(db) -> dict[str, Any]:
    """Create the single SMTP settings document on first use."""
    try:
        db[SETTINGS_COLLECTION].update_one(
            {"_id": SETTINGS_ID},
            {"$setOnInsert": default_settings()},
            upsert=True,
        )
    except DuplicateKeyError:
        pass
    return db[SETTINGS_COLLECTION].find_one({"_id": SETTINGS_ID}) or default_settings()


def load_settings(db=None) -> dict[str, Any]:
    db = db or admin_db()
    return ensure_settings(db)
