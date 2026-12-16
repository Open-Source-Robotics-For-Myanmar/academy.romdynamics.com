"""Dedicated administrator authentication.

One administrator account owns the whole system: no roles, no permissions.
It mirrors the student auth flow (JWT, revocable sessions, login history,
exponential backoff and best-effort Telegram audit) against its own database.
"""

from __future__ import annotations

import logging
import math
import os
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

import bcrypt
import httpx
import jwt
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from psycopg import connect
from psycopg.rows import dict_row
from pydantic import BaseModel, Field, model_validator

logger = logging.getLogger("admin-auth")
logging.basicConfig(level=logging.INFO)

DATABASE_URL = os.environ["ADMIN_DATABASE_URL"]
AUTH_SECRET = os.getenv("ADMIN_AUTH_SECRET", "dev-admin-secret-change-me")
TELEGRAM_SERVICE_URL = os.getenv(
    "TELEGRAM_SERVICE_URL", "http://08_telegram_bot_monitoring_api_logs:8000"
).rstrip("/")
TTL = int(os.getenv("ADMIN_AUTH_TTL_SECONDS", "3600"))
ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "").strip().lower()
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "")

ADMINS = '"11_admin_table"'
SESSIONS = '"11_admin_sessions"'
HISTORY = '"11_admin_login_history"'

app = FastAPI(title="ROM Dynamics Learn — admin auth", root_path="/api/admin/auth")

DDL = f'''
CREATE TABLE IF NOT EXISTS {ADMINS} (
    id SERIAL PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    full_name TEXT NOT NULL DEFAULT 'Administrator',
    password_hash TEXT NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS {SESSIONS} (
    id UUID PRIMARY KEY,
    admin_id INTEGER NOT NULL REFERENCES {ADMINS}(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ
);
CREATE TABLE IF NOT EXISTS {HISTORY} (
    id BIGSERIAL PRIMARY KEY,
    admin_id INTEGER,
    email TEXT,
    event TEXT NOT NULL,
    success BOOLEAN NOT NULL,
    failure_reason TEXT,
    ip_address TEXT,
    user_agent TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
'''


def db_connect():
    return connect(DATABASE_URL, row_factory=dict_row)


def init_db() -> None:
    with db_connect() as conn:
        conn.execute(DDL)
        if ADMIN_EMAIL and ADMIN_PASSWORD:
            row = conn.execute(
                f"SELECT id FROM {ADMINS} WHERE lower(email)=%s", (ADMIN_EMAIL,)
            ).fetchone()
            if not row:
                hashed = bcrypt.hashpw(ADMIN_PASSWORD.encode(), bcrypt.gensalt()).decode()
                conn.execute(
                    f"""INSERT INTO {ADMINS}(email,full_name,password_hash)
                        VALUES (%s,'Administrator',%s)""",
                    (ADMIN_EMAIL, hashed),
                )
                logger.info("Administrator account created from environment.")
        conn.commit()


init_db()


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


def create_token(conn, row: dict[str, Any]) -> str:
    now = datetime.now(timezone.utc)
    session_id = uuid.uuid4()
    expires = now + timedelta(seconds=TTL)
    conn.execute(
        f"INSERT INTO {SESSIONS}(id,admin_id,expires_at) VALUES (%s,%s,%s)",
        (session_id, row["id"], expires),
    )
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


def audit(conn, request: Request, row, email: str, event: str, reason=None) -> None:
    conn.execute(
        f"""INSERT INTO {HISTORY}
            (admin_id,email,event,success,failure_reason,ip_address,user_agent)
            VALUES (%s,%s,%s,%s,%s,%s,%s)""",
        (
            row["id"] if row else None,
            email,
            event,
            reason is None,
            reason,
            request.client.host if request.client else None,
            (request.headers.get("user-agent") or "")[:500] or None,
        ),
    )
    conn.commit()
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


def cooldown(conn, email: str) -> int:
    failures = conn.execute(
        f"""SELECT created_at FROM {HISTORY}
            WHERE lower(email)=%s AND success=FALSE
              AND created_at > now() - interval '15 minutes'
            ORDER BY created_at DESC""",
        (email,),
    ).fetchall()
    if len(failures) < 5:
        return 0
    elapsed = (datetime.now(timezone.utc) - failures[0]["created_at"]).total_seconds()
    wait = min(900, 30 * (2 ** max(0, len(failures) - 5)))
    return max(0, math.ceil(wait - elapsed))


def verify(conn, request: Request, email: str, password: str):
    wait = cooldown(conn, email)
    if wait:
        raise HTTPException(
            429, f"Too many attempts. Retry in {wait} seconds.",
            headers={"Retry-After": str(wait)},
        )
    row = conn.execute(
        f"SELECT * FROM {ADMINS} WHERE lower(email)=%s FOR UPDATE", (email,)
    ).fetchone()
    if not row or not bcrypt.checkpw(password.encode(), row["password_hash"].encode()):
        audit(conn, request, row, email, "SIGNIN_FAILED", "INVALID_CREDENTIALS")
        raise HTTPException(401, "Invalid administrator credentials.")
    if not row["is_active"]:
        audit(conn, request, row, email, "SIGNIN_FAILED", "INACTIVE_ACCOUNT")
        raise HTTPException(403, "This administrator account is inactive.")
    return row


def issue(conn, request: Request, row, event: str):
    token = create_token(conn, row)
    audit(conn, request, row, row["email"], event)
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
        with db_connect() as conn:
            row = conn.execute(f"SELECT count(*) AS n FROM {ADMINS}").fetchone()
        return {"status": "ok", "service": "admin-auth", "accounts": row["n"]}
    except Exception:
        raise HTTPException(503, "Database unavailable.")


@app.post("/signin")
def signin(payload: SigninRequest, request: Request):
    with db_connect() as conn:
        return issue(conn, request, verify(conn, request, payload.identity, payload.password), "SIGNIN")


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
    with db_connect() as conn:
        row = conn.execute(
            f"""SELECT a.*,s.id AS session_id FROM {ADMINS} a
                JOIN {SESSIONS} s ON s.admin_id=a.id
                WHERE a.id=%s AND s.id=%s AND s.revoked_at IS NULL
                  AND s.expires_at>now() AND a.is_active""",
            (admin_id, session_id),
        ).fetchone()
    if not row:
        raise HTTPException(401, "Please sign in again.")
    return row


@app.get("/me")
def me(row=Depends(session)):
    return public_admin(row)


@app.post("/logout")
def logout(request: Request, row=Depends(session)):
    with db_connect() as conn:
        changed = conn.execute(
            f"UPDATE {SESSIONS} SET revoked_at=now() WHERE id=%s AND revoked_at IS NULL",
            (row["session_id"],),
        )
        if changed.rowcount:
            audit(conn, request, row, row["email"], "LOGOUT")
    return {"ok": True}


@app.post("/password")
def change_password(payload: PasswordRequest, request: Request, row=Depends(session)):
    if len(payload.new_password.encode()) > 72:
        raise HTTPException(422, "Password must be at most 72 bytes.")
    if not bcrypt.checkpw(payload.current_password.encode(), row["password_hash"].encode()):
        raise HTTPException(401, "Current password is incorrect.")
    hashed = bcrypt.hashpw(payload.new_password.encode(), bcrypt.gensalt()).decode()
    with db_connect() as conn:
        conn.execute(
            f"UPDATE {ADMINS} SET password_hash=%s,updated_at=now() WHERE id=%s",
            (hashed, row["id"]),
        )
        conn.execute(
            f"UPDATE {SESSIONS} SET revoked_at=now() WHERE admin_id=%s AND revoked_at IS NULL",
            (row["id"],),
        )
        audit(conn, request, row, row["email"], "PASSWORD_CHANGED")
    return {"ok": True}
