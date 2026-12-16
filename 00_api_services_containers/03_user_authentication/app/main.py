"""PostgreSQL-backed password authentication, revocable sessions and audit trail."""
from uuid import uuid4, UUID
import logging
import math
import os
from datetime import datetime, timedelta, timezone
from typing import Any, Literal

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
ADMIN_EMAIL = os.getenv("ADMIN_EMAIL","").strip().lower()
AUTH_SECRET = os.environ.get("AUTH_SECRET", "dev-secret-change-me")
TELEGRAM_SERVICE_URL = os.environ.get("TELEGRAM_SERVICE_URL", "http://08_telegram_bot_monitoring_api_logs:8000")
TOKEN_TTL_SECONDS = int(os.environ.get("AUTH_TTL_SECONDS", "3600"))

app = FastAPI(title="ROM Dynamics Learn — auth", version="0.1.0", root_path="/api/auth")

USERS = '"01_user_authentication_table"'
LOGIN_HISTORY = '"21_user_login_history_table"'
PROFILE_CHANGES = '"24_user_profile_change_table"'


def migrate_profile_schema() -> None:
    """Applied on every start so existing volumes gain the profile columns."""
    with db_connect() as conn:
        conn.execute(
            'ALTER TABLE "01_user_authentication_table" '
            'ADD COLUMN IF NOT EXISTS icon text'
        )
        conn.execute(f"""
            CREATE TABLE IF NOT EXISTS {PROFILE_CHANGES} (
                id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                user_id bigint NOT NULL REFERENCES {USERS}(id) ON DELETE CASCADE,
                field text NOT NULL,
                old_value text,
                new_value text,
                changed_by text NOT NULL DEFAULT 'STUDENT',
                ip_address text,
                user_agent text,
                changed_at timestamptz NOT NULL DEFAULT now()
            )
        """)
        conn.execute(
            'CREATE INDEX IF NOT EXISTS profile_change_user '
            f'ON {PROFILE_CHANGES}(user_id, changed_at DESC)'
        )
        conn.commit()



class SignupRequest(BaseModel):
    phone_number: str = Field(pattern=r"^\+?[0-9][0-9 ()-]{5,22}$")
    country: str = Field(min_length=2, max_length=100,pattern=r"\S")
    education_or_career: str = Field(min_length=2,max_length=200,pattern=r"\S")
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


migrate_profile_schema()


def create_access_token(conn, user: dict[str, Any]) -> str:
    now = datetime.now(timezone.utc)
    session = uuid4()
    expires = now + timedelta(seconds=TOKEN_TTL_SECONDS)
    conn.execute('INSERT INTO "22_auth_sessions" (id,user_id,expires_at) VALUES (%s,%s,%s)',
                 (session,user["id"],expires))
    payload = {
        "jti": str(session),
        "sub": str(user["id"]),
        "email": user["email"],
        "role": user["role"],
        "iat": now,
        "exp": expires,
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
        "phoneNumber": row.get("phone_number"),
        "country": row.get("country"),
        "educationOrCareer": row.get("education_or_career"),
        "icon": row.get("icon"),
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
          AND event IN ('SIGNIN_FAILED','PASSWORD_RESET_FAILED','SIGNUP_FAILED')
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
        WHERE email = %s AND event IN ('SIGNIN','PASSWORD_RESET','SIGNUP') AND success = TRUE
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


def check_limit(conn, email):
    conn.execute("SELECT pg_advisory_xact_lock(hashtext(%s))", (email,))
    failures = recent_failed_signins(conn, email)
    last = last_successful_signin(conn, email)
    if last:
        failures = [row for row in failures if row["created_at"] > last]
    wait = signin_retry_after(failures, datetime.now(timezone.utc))
    if wait:
        raise HTTPException(429, f"Too many attempts. Retry in {wait} seconds.",
                            headers={"Retry-After": str(wait)})


def audit(conn, request, row, email, event, reason=None):
    record_login(conn, user_id=row["id"] if row else None, email=email,
                 event=event, success=reason is None, request=request, failure_reason=reason)
    conn.commit()
    notify_telegram(event, {"email": email}, f"{event} · {email}")


def issue(conn, request, row, event):
    token = create_access_token(conn, row)
    audit(conn, request, row, row["email"], event)
    return {"access_token": token, "token_type": "bearer",
            "expires_in": TOKEN_TTL_SECONDS, "user": public_user(row)}


@app.post("/signup", status_code=201)
def signup(payload: SignupRequest, request: Request):
    with db_connect() as conn:
        check_limit(conn, payload.email)
        if payload.email == ADMIN_EMAIL:
            audit(conn, request, None, payload.email, "SIGNUP_FAILED", "RESERVED_EMAIL")
            raise HTTPException(409, "This address is reserved for the administrator.")
        if len(payload.full_name) < 2:
            raise HTTPException(422, "Full name must have at least two characters.")
        row = conn.execute(
            f"""INSERT INTO {USERS} (full_name,email,password_hash,phone_number,country,education_or_career)
                VALUES (%s,%s,%s,%s,%s,%s)
                ON CONFLICT DO NOTHING RETURNING *""",
            (payload.full_name, payload.email,
             bcrypt.hashpw(payload.password.encode(), bcrypt.gensalt()).decode(),
             payload.phone_number,payload.country.strip(),payload.education_or_career.strip()),
        ).fetchone()
        if not row:
            audit(conn, request, None, payload.email, "SIGNUP_FAILED", "EMAIL_IN_USE")
            raise HTTPException(409, "An account with this email already exists.")
        return issue(conn, request, row, "SIGNUP")


def verify(conn, request, payload, event):
    check_limit(conn, payload.email)
    row = conn.execute(f"SELECT * FROM {USERS} WHERE lower(email)=%s FOR UPDATE",
                       (payload.email,)).fetchone()
    if not row or not row["password_hash"] or not bcrypt.checkpw(
        payload.password.encode(), row["password_hash"].encode()
    ):
        audit(conn, request, row, payload.email, event + "_FAILED", "INVALID_CREDENTIALS")
        raise HTTPException(401, "Invalid email or password.")
    if not row["is_active"]:
        audit(conn, request, row, payload.email, event + "_FAILED", "INACTIVE_ACCOUNT")
        raise HTTPException(403, "This account is inactive.")
    return row


@app.post("/signin")
def signin(payload: SigninRequest, request: Request):
    with db_connect() as conn:
        return issue(conn, request, verify(conn, request, payload, "SIGNIN"), "SIGNIN")


class ResetRequest(SigninRequest):
    new_password: str = Field(min_length=8, max_length=72)

    @field_validator("new_password")
    @classmethod
    def validate_new_password(cls, value):
        return SignupRequest.password_limit(value)


@app.post("/reset-password")
def reset_password(payload: ResetRequest, request: Request):
    with db_connect() as conn:
        row = verify(conn, request, payload, "PASSWORD_RESET")
        if payload.password == payload.new_password:
            raise HTTPException(422, "Choose a different password.")
        hashed = bcrypt.hashpw(payload.new_password.encode(), bcrypt.gensalt()).decode()
        conn.execute(f"UPDATE {USERS} SET password_hash=%s,updated_at=now() WHERE id=%s",
                     (hashed, row["id"]))
        conn.execute('UPDATE "22_auth_sessions" SET revoked_at=now() WHERE user_id=%s AND revoked_at IS NULL',
                     (row["id"],))
        audit(conn, request, row, payload.email, "PASSWORD_RESET")
    return {"ok": True}


def session(authorization: str | None = Header(default=None)):
    scheme, _, token = (authorization or "").partition(" ")
    if scheme.lower() != "bearer":
        raise HTTPException(401, "Missing bearer token.")
    try:
        payload = jwt.decode(token.strip(), AUTH_SECRET, algorithms=["HS256"],
                             options={"require": ["sub","exp","jti"]})
        user_id, session_id = int(payload["sub"]), UUID(payload["jti"])
    except (jwt.InvalidTokenError, ValueError, TypeError, AttributeError):
        raise HTTPException(401, "Invalid or expired token.")
    with db_connect() as conn:
        row = conn.execute(
            f"""SELECT u.*,s.id AS session_id FROM {USERS} u
                JOIN "22_auth_sessions" s ON s.user_id=u.id
                WHERE u.id=%s AND s.id=%s AND s.revoked_at IS NULL
                  AND s.expires_at>now() AND u.is_active""", (user_id,session_id)
        ).fetchone()
    if not row:
        raise HTTPException(401, "Please sign in again.")
    return row


@app.get("/me")
def me(row=Depends(session)):
    return public_user(row)


@app.post("/logout")
def logout(request: Request, row=Depends(session)):
    with db_connect() as conn:
        changed = conn.execute(
            'UPDATE "22_auth_sessions" SET revoked_at=now() WHERE id=%s AND revoked_at IS NULL',
            (row["session_id"],)
        )
        if changed.rowcount:
            audit(conn, request, row, row["email"], "LOGOUT")
    return {"ok": True}


class HelpRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    contact_via: Literal["phone","email"]


@app.post("/password-help", status_code=202)
def password_help(payload: HelpRequest):
    # Use only verified staff workflows to act on requests. Never reset here.
    with db_connect() as conn:
        row = conn.execute(f"""SELECT id FROM {USERS} WHERE lower(email)=%s AND is_active
                               FOR UPDATE""",(payload.email.strip().lower(),)).fetchone()
        if row:
            request = conn.execute("""
                INSERT INTO "23_password_help_requests"(user_id,contact_via)
                SELECT %s,%s WHERE NOT EXISTS (
                    SELECT 1 FROM "23_password_help_requests"
                    WHERE user_id=%s AND requested_at > now() - interval '15 minutes'
                ) RETURNING id""", (row["id"],payload.contact_via,row["id"])).fetchone()
            if request:
                conn.commit()
                notify_telegram("PASSWORD_HELP", {},
                    f"Password help #{request['id']} · student #{row['id']} · contact by {payload.contact_via}")
    return {"accepted": True}


# ---------------------------------------------------------------------------
# Phase 10 — self-service profile changes with password confirmation + audit
# ---------------------------------------------------------------------------

class ProfileUpdate(BaseModel):
    password: str = Field(min_length=1, max_length=128)
    full_name: str | None = Field(default=None, min_length=2, max_length=120)
    email: str | None = Field(default=None, min_length=3, max_length=254)
    phone_number: str | None = Field(default=None, max_length=30)
    country: str | None = Field(default=None, max_length=100)
    education_or_career: str | None = Field(default=None, max_length=200)
    icon: str | None = Field(default=None, pattern=r"^[a-z0-9_]{1,60}$")
    new_password: str | None = Field(default=None, min_length=8, max_length=72)

    @field_validator("full_name", "country", "education_or_career", "phone_number")
    @classmethod
    def trim(cls, value: str | None) -> str | None:
        return value.strip() if value is not None else None

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip().lower()
        if "@" not in value or value.startswith("@") or value.endswith("@"):
            raise ValueError("A valid email address is required.")
        return value


PROFILE_FIELDS = {
    "full_name": "full_name",
    "email": "email",
    "phone_number": "phone_number",
    "country": "country",
    "education_or_career": "education_or_career",
    "icon": "icon",
}


@app.get("/profile")
def profile(row=Depends(session)):
    return public_user(row)


@app.get("/profile/changes")
def profile_changes(row=Depends(session)):
    with db_connect() as conn:
        rows = conn.execute(
            f"""SELECT field,old_value,new_value,changed_by,changed_at
                FROM {PROFILE_CHANGES} WHERE user_id=%s
                ORDER BY changed_at DESC LIMIT 30""",
            (row["id"],),
        ).fetchall()
    return {
        "items": [
            {
                "field": item["field"],
                "oldValue": item["old_value"],
                "newValue": item["new_value"],
                "changedBy": item["changed_by"],
                "changedAt": item["changed_at"].isoformat(),
            }
            for item in rows
        ]
    }


@app.put("/profile")
def update_profile(payload: ProfileUpdate, request: Request, row=Depends(session)):
    if not bcrypt.checkpw(payload.password.encode(), row["password_hash"].encode()):
        raise HTTPException(401, "Current password is incorrect.")

    wanted: dict[str, str] = {}
    for field, column in PROFILE_FIELDS.items():
        value = getattr(payload, field)
        if value is None:
            continue
        current = row.get(column)
        if current is None and value == "":
            continue
        if value != current:
            wanted[column] = value

    with db_connect() as conn:
        if "email" in wanted:
            taken = conn.execute(
                f"SELECT id FROM {USERS} WHERE lower(email)=%s AND id<>%s",
                (wanted["email"], row["id"]),
            ).fetchone()
            if taken:
                raise HTTPException(409, "An account with this email already exists.")

        for column, value in wanted.items():
            conn.execute(
                f"UPDATE {USERS} SET {column}=%s,updated_at=now() WHERE id=%s",
                (value, row["id"]),
            )
            conn.execute(
                f"""INSERT INTO {PROFILE_CHANGES}
                    (user_id,field,old_value,new_value,changed_by,ip_address,user_agent)
                    VALUES (%s,%s,%s,%s,'STUDENT',%s,%s)""",
                (
                    row["id"],
                    column,
                    str(row.get(column)) if row.get(column) is not None else None,
                    value,
                    request.client.host if request.client else None,
                    (request.headers.get("user-agent") or "")[:500] or None,
                ),
            )

        if payload.new_password:
            hashed = bcrypt.hashpw(payload.new_password.encode(), bcrypt.gensalt()).decode()
            conn.execute(
                f"UPDATE {USERS} SET password_hash=%s,updated_at=now() WHERE id=%s",
                (hashed, row["id"]),
            )
            conn.execute(
                'UPDATE "22_auth_sessions" SET revoked_at=now() '
                'WHERE user_id=%s AND revoked_at IS NULL',
                (row["id"],),
            )
            conn.execute(
                f"""INSERT INTO {PROFILE_CHANGES}
                    (user_id,field,changed_by,ip_address,user_agent)
                    VALUES (%s,'password_hash','STUDENT',%s,%s)""",
                (
                    row["id"],
                    request.client.host if request.client else None,
                    (request.headers.get("user-agent") or "")[:500] or None,
                ),
            )

        conn.commit()
        updated = conn.execute(f"SELECT * FROM {USERS} WHERE id=%s", (row["id"],)).fetchone()

    notify_telegram("PROFILE_UPDATED", {"email": updated["email"]},
                    f"Profile updated · student #{row['id']} · {', '.join(wanted) or 'password'}")
    return public_user(updated)
