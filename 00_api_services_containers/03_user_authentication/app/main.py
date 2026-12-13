"""Authentication service for the ROM Dynamics Learn phase 1 slice.

Responsibilities:
- password sign up / sign in
- PostgreSQL login history (including failed attempts)
- JWT access tokens
- Telegram notifications for successful sign up / sign in

Email sending and Google ID-token verification are intentionally outside this
first slice; the README marks them as later steps.
"""

from __future__ import annotations

import logging
import math
import os
from datetime import datetime, timedelta, timezone
from typing import Any

import bcrypt
import httpx
import jwt
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from psycopg import connect
from psycopg.rows import dict_row
from pydantic import BaseModel, Field, field_validator

logger = logging.getLogger("auth")
logging.basicConfig(level=logging.INFO)

DATABASE_URL = os.environ["DATABASE_URL"]
AUTH_SECRET = os.environ.get("AUTH_SECRET", "dev-secret-change-me")
TELEGRAM_SERVICE_URL = os.environ.get("TELEGRAM_SERVICE_URL", "http://08_telegram_bot_monitoring_api_logs:8000")
TOKEN_TTL_SECONDS = int(os.environ.get("AUTH_TTL_SECONDS", "3600"))

app = FastAPI(title="ROM Dynamics Learn — auth", version="0.1.0", root_path="/api/auth")

USERS = '"01_user_authentication_table"'
LOGIN_HISTORY = '"21_user_login_history_table"'


class SignupRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=8, max_length=128)

    @field_validator("full_name", "email")
    @classmethod
    def normalize_text(cls, value: str) -> str:
        return value.strip()

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        value = value.strip().lower()
        if "@" not in value or value.startswith("@") or value.endswith("@"):
            raise ValueError("A valid email address is required.")
        if len(value.encode()) > 254:
            raise ValueError("Email is too long.")
        return value

    @field_validator("password")
    @classmethod
    def password_limit(cls, value: str) -> str:
        if len(value.encode("utf-8")) > 72:
            raise ValueError("Password must be at most 72 bytes.")
        return value


class SigninRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=72)

    @field_validator("password")
    @classmethod
    def password_limit(cls, value: str) -> str:
        if len(value.encode("utf-8")) > 72:
            raise ValueError("Password must be at most 72 bytes.")
        return value

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        value = value.strip().lower()
        if "@" not in value:
            raise ValueError("A valid email address is required.")
        return value


def db_connect():
    return connect(DATABASE_URL, row_factory=dict_row)


def create_access_token(user: dict[str, Any]) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user["id"]),
        "email": user["email"],
        "role": user["role"],
        "iat": now,
        "exp": now + timedelta(seconds=TOKEN_TTL_SECONDS),
    }
    return jwt.encode(payload, AUTH_SECRET, algorithm="HS256")


def public_user(row: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": row["id"],
        "fullName": row["full_name"],
        "email": row["email"],
        "role": row["role"],
        "isActive": row["is_active"],
        "createdAt": row["created_at"].isoformat() if row["created_at"] else None,
    }


def record_login(
    conn,
    *,
    user_id: int | None,
    email: str,
    event: str,
    success: bool,
    request: Request,
    failure_reason: str | None = None,
) -> None:
    user_agent = (request.headers.get("user-agent") or "")[:500] or None
    ip_address = request.client.host if request.client else None
    conn.execute(
        f"""
        INSERT INTO {LOGIN_HISTORY}
            (user_id, email, event, success, failure_reason, ip_address, user_agent)
        VALUES (%s, %s, %s, %s, %s, %s, %s)
        """,
        (user_id, email, event, success, failure_reason, ip_address, user_agent),
    )


def notify_telegram(event: str, user: dict[str, Any], message: str) -> None:
    """Best-effort notification; auth must not fail because Telegram is unavailable."""
    try:
        with httpx.Client(timeout=4.0) as client:
            response = client.post(
                f"{TELEGRAM_SERVICE_URL}/notify",
                json={
                    "event": event,
                    "user": user,
                    "message": message,
                    "metadata": {"source": "03_user_authentication"},
                },
            )
            if response.status_code >= 400:
                logger.warning("Telegram notification failed: %s %s", response.status_code, response.text[:500])
    except Exception:
        logger.warning("Telegram notification could not be sent", exc_info=True)


def recent_failed_signins(conn, email: str) -> list[dict[str, Any]]:
    return conn.execute(
        f"""
        SELECT created_at
        FROM {LOGIN_HISTORY}
        WHERE email = %s
          AND event = 'SIGNIN_FAILED'
          AND success = FALSE
          AND created_at > now() - interval '15 minutes'
        ORDER BY created_at DESC
        """,
        (email,),
    ).fetchall()


def last_successful_signin(conn, email: str) -> datetime | None:
    row = conn.execute(
        f"""
        SELECT MAX(created_at) AS last_success
        FROM {LOGIN_HISTORY}
        WHERE email = %s AND event = 'SIGNIN' AND success = TRUE
        """,
        (email,),
    ).fetchone()
    return row["last_success"] if row else None


def retry_after_for_failures(failure_count: int) -> int:
    # 5th failure: 30s; 6th: 60s; 7th: 120s ... capped at 15 minutes.
    return min(900, 30 * (2 ** max(0, failure_count - 5)))


def signin_retry_after(failures, now):
    """Return remaining cooldown seconds; blocked attempts do not extend it."""
    if len(failures) < 5:
        return 0
    elapsed = (now - failures[0]["created_at"]).total_seconds()
    return max(0, math.ceil(retry_after_for_failures(len(failures)) - elapsed))


@app.get("/health")
def health():
    try:
        with db_connect() as conn:
            conn.execute("SELECT 1").fetchone()
        return {"status": "ok", "service": "auth", "database": "ok"}
    except Exception:
        logger.warning("Auth health check failed", exc_info=True)
        raise HTTPException(status_code=503, detail="Database unavailable.")


@app.post("/signup", status_code=201)
def signup(payload: SignupRequest, request: Request):
    password_hash = bcrypt.hashpw(payload.password.encode("utf-8"), bcrypt.gensalt()).decode("ascii")

    with db_connect() as conn:
        try:
            existing = conn.execute(
                f"SELECT id FROM {USERS} WHERE lower(email) = lower(%s)",
                (payload.email,),
            ).fetchone()
            if existing:
                raise HTTPException(status_code=409, detail="An account with this email already exists.")

            row = conn.execute(
                f"""
                INSERT INTO {USERS}
                    (full_name, email, password_hash, role, is_active)
                VALUES (%s, %s, %s, 'STUDENT', TRUE)
                RETURNING id, full_name, email, role, is_active, created_at
                """,
                (payload.full_name, payload.email, password_hash),
            ).fetchone()

            record_login(
                conn,
                user_id=row["id"],
                email=payload.email,
                event="SIGNUP",
                success=True,
                request=request,
            )
            conn.commit()
        except HTTPException:
            conn.rollback()
            raise
        except Exception:
            conn.rollback()
            raise

    user = public_user(row)
    notify_telegram(
        "SIGNUP",
        user,
        f"New sign-up: {user['fullName']} <{user['email']}>",
    )
    return {
        "access_token": create_access_token(row),
        "token_type": "bearer",
        "expires_in": TOKEN_TTL_SECONDS,
        "user": user,
    }


@app.post("/signin")
def signin(payload: SigninRequest, request: Request):
    with db_connect() as conn:
        user = conn.execute(
            f"""
            SELECT id, full_name, email, password_hash, role, is_active, created_at
            FROM {USERS}
            WHERE lower(email) = lower(%s)
            """,
            (payload.email,),
        ).fetchone()

        failures = recent_failed_signins(conn, payload.email)
        success_at = last_successful_signin(conn, payload.email)
        if success_at is not None:
            failures = [f for f in failures if f["created_at"] > success_at]

        remaining = signin_retry_after(failures, datetime.now(timezone.utc))
        if remaining:
            raise HTTPException(
                status_code=429,
                detail="Too many failed sign-in attempts. Please wait before trying again.",
                headers={"Retry-After": str(remaining)},
            )

        if (
            user is None
            or not user["password_hash"]
            or not bcrypt.checkpw(payload.password.encode("utf-8"), user["password_hash"].encode("ascii"))
        ):
            record_login(
                conn,
                user_id=user["id"] if user else None,
                email=payload.email,
                event="SIGNIN_FAILED",
                success=False,
                request=request,
                failure_reason="INVALID_CREDENTIALS",
            )
            conn.commit()
            raise HTTPException(status_code=401, detail="Invalid email or password.")

        if not user["is_active"]:
            record_login(
                conn,
                user_id=user["id"],
                email=payload.email,
                event="SIGNIN_FAILED",
                success=False,
                request=request,
                failure_reason="INACTIVE_ACCOUNT",
            )
            conn.commit()
            raise HTTPException(status_code=403, detail="This account is inactive.")

        record_login(
            conn,
            user_id=user["id"],
            email=payload.email,
            event="SIGNIN",
            success=True,
            request=request,
        )
        conn.commit()

    public = public_user(user)
    notify_telegram(
        "SIGNIN",
        public,
        f"Sign-in: {public['fullName']} <{public['email']}>",
    )
    return {
        "access_token": create_access_token(user),
        "token_type": "bearer",
        "expires_in": TOKEN_TTL_SECONDS,
        "user": public,
    }


def current_user(authorization: str | None = Header(default=None)) -> dict[str, Any]:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token.")
    token = authorization.split(" ", 1)[1].strip()
    try:
        payload = jwt.decode(token, AUTH_SECRET, algorithms=["HS256"])
        user_id = int(payload["sub"])
    except Exception:
        raise HTTPException(status_code=401, detail="Invalid or expired token.")

    with db_connect() as conn:
        user = conn.execute(
            f"""
            SELECT id, full_name, email, role, is_active, created_at
            FROM {USERS}
            WHERE id = %s
            """,
            (user_id,),
        ).fetchone()

    if user is None or not user["is_active"]:
        raise HTTPException(status_code=401, detail="Account is not active.")
    return public_user(user)


@app.get("/me")
def me(user: dict[str, Any] = Depends(current_user)):
    return user
