"""Dedicated administrator authentication.

One administrator account owns the whole system: no roles, no permissions.
It mirrors the student auth flow (JWT, revocable sessions, login history,
exponential backoff and best-effort Telegram audit) against its own database.
"""

from __future__ import annotations

import logging
import os
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

import bcrypt
import httpx
import jwt
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from pydantic import BaseModel, Field, model_validator

from db import get_db, next_id, utcnow
from login_lockout import clear_failures, record_failure, remaining_seconds

logger = logging.getLogger("admin-auth")
logging.basicConfig(level=logging.INFO)

DATABASE_URL = os.environ.get("ADMIN_DATABASE_URL")
AUTH_SECRET = os.getenv("ADMIN_AUTH_SECRET", "dev-admin-secret-change-me")
TELEGRAM_SERVICE_URL = os.getenv(
    "TELEGRAM_SERVICE_URL", "http://08_telegram_bot_monitoring_api_logs:8000"
).rstrip("/")
TTL = int(os.getenv("ADMIN_AUTH_TTL_SECONDS", "3600"))
ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "").strip().lower()
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "")

ADMINS = "admins"
SESSIONS = "admin_sessions"
HISTORY = "admin_login_history"
LOCKOUTS = "admin_login_lockouts"

app = FastAPI(title="ROM Dynamics Learn — admin auth", root_path="/api/admin/auth")


def get_admin_db():
    """Return the dedicated administrator MongoDB database."""
    return get_db(env="ADMIN_DATABASE_URL")


def ensure_indexes() -> None:
    """Create indexes idempotently and bootstrap the environment admin account."""
    db = get_admin_db()
    db[ADMINS].create_index("email", unique=True)
    db[SESSIONS].create_index("id")
    db[SESSIONS].create_index("admin_id")
    db[HISTORY].create_index([("email", 1), ("created_at", -1)])
    db[HISTORY].create_index([("admin_id", 1), ("created_at", -1)])
    if ADMIN_EMAIL and ADMIN_PASSWORD:
        if not db[ADMINS].find_one({"email": ADMIN_EMAIL}):
            hashed = bcrypt.hashpw(ADMIN_PASSWORD.encode(), bcrypt.gensalt()).decode()
            now = utcnow()
            db[ADMINS].insert_one({
                "id": next_id(db, ADMINS),
                "email": ADMIN_EMAIL,
                "full_name": "Administrator",
                "password_hash": hashed,
                "is_active": True,
                "created_at": now,
                "updated_at": now,
            })
            logger.info("Administrator account created from environment.")


# Older code imported ``init_db``; keep the name working without any DDL.
init_db = ensure_indexes


ensure_indexes()


class SigninRequest(BaseModel):
    username: str = Field(default="", max_length=254)
    email: str = Field(default="", max_length=254)
    password: str = Field(min_length=1, max_length=128)

    @model_validator(mode="after")
    def identity_required(self):
        if not (self.username or self.email).strip():
            raise ValueError("Enter the administrator account.")
        return self

    @property
    def identity(self) -> str:
        return (self.email or self.username).strip().lower()


class PasswordRequest(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=12, max_length=128)


def public_admin(row: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": row["id"],
        "fullName": row["full_name"],
        "email": row["email"],
        "role": "ADMIN",
        "isActive": row["is_active"],
        "createdAt": row["created_at"].isoformat() if row["created_at"] else None,
    }


def create_token(db, row: dict[str, Any]) -> str:
    now = utcnow()
    session_id = uuid.uuid4()
    expires = now + timedelta(seconds=TTL)
    db[SESSIONS].insert_one({
        "id": str(session_id),
        "admin_id": row["id"],
        "created_at": now,
        "expires_at": expires,
        "revoked_at": None,
    })
    return jwt.encode(
        {
            "jti": str(session_id),
            "sub": str(row["id"]),
            "email": row["email"],
            "role": "ADMIN",
            "iat": now,
            "exp": expires,
        },
        AUTH_SECRET,
        algorithm="HS256",
    )


def audit(db, request: Request, row, email: str, event: str, reason=None) -> None:
    db[HISTORY].insert_one({
        "id": next_id(db, HISTORY),
        "admin_id": row["id"] if row else None,
        "email": email,
        "event": event,
        "success": reason is None,
        "failure_reason": reason,
        "ip_address": request.client.host if request.client else None,
        "user_agent": (request.headers.get("user-agent") or "")[:500] or None,
        "created_at": utcnow(),
    })
    try:
        with httpx.Client(timeout=4.0) as client:
            client.post(
                f"{TELEGRAM_SERVICE_URL}/notify",
                json={
                    "event": event,
                    "user": {"email": email},
                    "message": f"{event} · {email}",
                    "metadata": {"source": "11_admin_authentication"},
                },
            )
    except Exception:
        logger.warning("Telegram notification could not be sent", exc_info=True)


def check_lockout(db, email: str) -> None:
    wait = remaining_seconds(db[LOCKOUTS], email)
    if wait:
        raise HTTPException(
            429,
            f"Too many attempts. Retry in {wait} seconds.",
            headers={"Retry-After": str(wait)},
        )


def verify(db, request: Request, email: str, password: str):
    check_lockout(db, email)
    row = db[ADMINS].find_one({"email": email})
    if not row or not bcrypt.checkpw(password.encode(), row["password_hash"].encode()):
        audit(db, request, row, email, "SIGNIN_FAILED", "INVALID_CREDENTIALS")
        wait = record_failure(db[LOCKOUTS], email)
        if wait:
            raise HTTPException(
                429,
                f"Too many attempts. Retry in {wait} seconds.",
                headers={"Retry-After": str(wait)},
            )
        raise HTTPException(401, "Invalid administrator credentials.")
    if not row["is_active"]:
        audit(db, request, row, email, "SIGNIN_FAILED", "INACTIVE_ACCOUNT")
        raise HTTPException(403, "This administrator account is inactive.")
    clear_failures(db[LOCKOUTS], email)
    return row


def issue(db, request: Request, row, event: str):
    token = create_token(db, row)
    audit(db, request, row, row["email"], event)
    return {
        "access_token": token,
        "token": token,
        "token_type": "bearer",
        "expires_in": TTL,
        "user": public_admin(row),
    }


@app.get("/health")
def health():
    try:
        count = get_admin_db()[ADMINS].count_documents({})
        return {"status": "ok", "service": "admin-auth", "accounts": count}
    except Exception:
        raise HTTPException(503, "Database unavailable.")


@app.post("/signin")
def signin(payload: SigninRequest, request: Request):
    db = get_admin_db()
    return issue(db, request, verify(db, request, payload.identity, payload.password), "SIGNIN")


def session(authorization: str | None = Header(default=None)):
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer":
        raise HTTPException(401, "Missing bearer token.")
    try:
        claims = jwt.decode(
            token.strip(), AUTH_SECRET, algorithms=["HS256"],
            options={"require": ["sub", "exp", "jti"]},
        )
        admin_id, session_id = int(claims["sub"]), uuid.UUID(claims["jti"])
    except (jwt.InvalidTokenError, ValueError, TypeError, AttributeError):
        raise HTTPException(401, "Invalid or expired token.")
    db = get_admin_db()
    row = db[ADMINS].find_one({"id": admin_id})
    active = db[SESSIONS].find_one({
        "id": str(session_id),
        "admin_id": admin_id,
        "revoked_at": None,
        "expires_at": {"$gt": utcnow()},
    })
    if not row or not active or not row.get("is_active"):
        raise HTTPException(401, "Please sign in again.")
    row["session_id"] = active["id"]
    return row


@app.get("/me")
def me(row=Depends(session)):
    return public_admin(row)


@app.post("/logout")
def logout(request: Request, row=Depends(session)):
    db = get_admin_db()
    changed = db[SESSIONS].update_one(
        {"id": row["session_id"], "revoked_at": None},
        {"$set": {"revoked_at": utcnow()}},
    )
    if changed.modified_count:
        audit(db, request, row, row["email"], "LOGOUT")
    return {"ok": True}


@app.post("/password")
def change_password(payload: PasswordRequest, request: Request, row=Depends(session)):
    if len(payload.new_password.encode()) > 72:
        raise HTTPException(422, "Password must be at most 72 bytes.")
    if not bcrypt.checkpw(payload.current_password.encode(), row["password_hash"].encode()):
        raise HTTPException(401, "Current password is incorrect.")
    hashed = bcrypt.hashpw(payload.new_password.encode(), bcrypt.gensalt()).decode()
    db = get_admin_db()
    db[ADMINS].update_one(
        {"id": row["id"]},
        {"$set": {"password_hash": hashed, "updated_at": utcnow()}},
    )
    db[SESSIONS].update_many(
        {"admin_id": row["id"], "revoked_at": None},
        {"$set": {"revoked_at": utcnow()}},
    )
    clear_failures(db[LOCKOUTS], row["email"])
    audit(db, request, row, row["email"], "PASSWORD_CHANGED")
    return {"ok": True}
