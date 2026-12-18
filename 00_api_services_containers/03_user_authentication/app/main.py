"""MongoDB-backed password authentication, revocable sessions and audit trail."""
from uuid import uuid4, UUID
import logging
import os
from datetime import timedelta, timezone
from typing import Any, Literal

import bcrypt
import httpx
import jwt
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from pymongo.errors import DuplicateKeyError
from pydantic import BaseModel, Field, field_validator

from db import get_db, next_id, utcnow
from login_lockout import clear_failures, record_failure, remaining_seconds

logger = logging.getLogger("auth")
logging.basicConfig(level=logging.INFO)

DATABASE_URL = os.environ.get("DATABASE_URL")
ADMIN_EMAIL = os.getenv("ADMIN_EMAIL","").strip().lower()
AUTH_SECRET = os.environ.get("AUTH_SECRET", "dev-secret-change-me")
TELEGRAM_SERVICE_URL = os.environ.get("TELEGRAM_SERVICE_URL", "http://08_telegram_bot_monitoring_api_logs:8000")
TOKEN_TTL_SECONDS = int(os.environ.get("AUTH_TTL_SECONDS", "3600"))

app = FastAPI(title="ROM Dynamics Learn — auth", version="0.1.0", root_path="/api/auth")

USERS = "users"
AUTH_SESSIONS = "auth_sessions"
LOGIN_HISTORY = "login_history"
PASSWORD_HELP_REQUESTS = "password_help_requests"
PROFILE_CHANGES = "profile_changes"
LOGIN_LOCKOUTS = "login_lockouts"
# Kept for modules that imported the old session constant name.
SESSIONS = AUTH_SESSIONS


def ensure_indexes() -> None:
    """Create the collection indexes on every start (idempotent, no DDL)."""
    db = get_db()
    db[USERS].create_index("email", unique=True)
    db[AUTH_SESSIONS].create_index("id")
    db[AUTH_SESSIONS].create_index("user_id")
    db[LOGIN_HISTORY].create_index([("email", 1), ("created_at", -1)])
    db[LOGIN_HISTORY].create_index([("user_id", 1), ("created_at", -1)])
    db[PROFILE_CHANGES].create_index([("user_id", 1), ("changed_at", -1)])
    db[PASSWORD_HELP_REQUESTS].create_index([("user_id", 1), ("requested_at", -1)])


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


ensure_indexes()


def create_access_token(db, user: dict[str, Any]) -> str:
    now = utcnow()
    session = uuid4()
    expires = now + timedelta(seconds=TOKEN_TTL_SECONDS)
    db[AUTH_SESSIONS].insert_one({
        "id": str(session),
        "user_id": user["id"],
        "created_at": now,
        "expires_at": expires,
        "revoked_at": None,
    })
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
    email = row.get("email", "")
    username = (row.get("full_name") or "").strip()
    if not username or username.casefold() == email.casefold():
        username = email.partition("@")[0] or "Student"
    return {
        "id": row["id"],
        "username": username,
        "fullName": username,
        "email": email,
        "role": row["role"],
        "isActive": row["is_active"],
        "createdAt": row["created_at"].isoformat() if row["created_at"] else None,
        "phoneNumber": row.get("phone_number"),
        "country": row.get("country"),
        "educationOrCareer": row.get("education_or_career"),
        "icon": row.get("icon"),
        "visibility": row.get("visibility", "PRIVATE"),
    }


def record_login(
    db,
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
    db[LOGIN_HISTORY].insert_one({
        "id": next_id(db, LOGIN_HISTORY),
        "user_id": user_id,
        "email": email,
        "event": event,
        "success": success,
        "failure_reason": failure_reason,
        "ip_address": ip_address,
        "user_agent": user_agent,
        "created_at": utcnow(),
    })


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


def login_lockout_key(scope: str, email: str) -> str:
    return f"{scope}:{email.strip().lower()}"


def check_login_lockout(db, email: str, scope: str) -> None:
    wait = remaining_seconds(db[LOGIN_LOCKOUTS], login_lockout_key(scope, email))
    if wait:
        raise HTTPException(
            429,
            f"Too many attempts. Retry in {wait} seconds.",
            headers={"Retry-After": str(wait)},
        )


def register_bad_password(db, email: str, scope: str) -> None:
    wait = record_failure(db[LOGIN_LOCKOUTS], login_lockout_key(scope, email))
    if wait:
        raise HTTPException(
            429,
            f"Too many attempts. Retry in {wait} seconds.",
            headers={"Retry-After": str(wait)},
        )


@app.get("/health")
def health():
    try:
        get_db().command("ping")
        return {"status": "ok", "service": "auth", "database": "ok"}
    except Exception:
        logger.warning("Auth health check failed", exc_info=True)
        raise HTTPException(status_code=503, detail="Database unavailable.")


def audit(db, request, row, email, event, reason=None):
    record_login(db, user_id=row["id"] if row else None, email=email,
                 event=event, success=reason is None, request=request, failure_reason=reason)
    notify_telegram(event, {"email": email}, f"{event} · {email}")


def issue(db, request, row, event):
    token = create_access_token(db, row)
    audit(db, request, row, row["email"], event)
    return {"access_token": token, "token_type": "bearer",
            "expires_in": TOKEN_TTL_SECONDS, "user": public_user(row)}


@app.post("/signup", status_code=201)
def signup(payload: SignupRequest, request: Request):
    db = get_db()
    if payload.email == ADMIN_EMAIL:
        audit(db, request, None, payload.email, "SIGNUP_FAILED", "RESERVED_EMAIL")
        raise HTTPException(409, "This address is reserved for the administrator.")
    if len(payload.full_name) < 2:
        raise HTTPException(422, "Full name must have at least two characters.")
    now = utcnow()
    row = {
        "id": next_id(db, USERS),
        "full_name": payload.full_name,
        "email": payload.email,
        "password_hash": bcrypt.hashpw(payload.password.encode(), bcrypt.gensalt()).decode(),
        "phone_number": payload.phone_number,
        "country": payload.country.strip(),
        "education_or_career": payload.education_or_career.strip(),
        "role": "STUDENT",
        "is_active": True,
        "icon": None,
        "visibility": "PRIVATE",
        "created_at": now,
        "updated_at": now,
    }
    try:
        db[USERS].insert_one(row)
    except DuplicateKeyError:
        audit(db, request, None, payload.email, "SIGNUP_FAILED", "EMAIL_IN_USE")
        raise HTTPException(409, "An account with this email already exists.")
    return issue(db, request, row, "SIGNUP")


def verify(db, request, payload, event):
    scope = "signin" if event == "SIGNIN" else "password-reset"
    check_login_lockout(db, payload.email, scope)
    row = db[USERS].find_one({"email": payload.email})
    if not row or not row.get("password_hash") or not bcrypt.checkpw(
        payload.password.encode(), row["password_hash"].encode()
    ):
        audit(db, request, row, payload.email, event + "_FAILED", "INVALID_CREDENTIALS")
        register_bad_password(db, payload.email, scope)
        raise HTTPException(401, "Invalid email or password.")
    if not row["is_active"]:
        audit(db, request, row, payload.email, event + "_FAILED", "INACTIVE_ACCOUNT")
        raise HTTPException(403, "This account is inactive.")
    clear_failures(db[LOGIN_LOCKOUTS], login_lockout_key(scope, payload.email))
    return row


@app.post("/signin")
def signin(payload: SigninRequest, request: Request):
    db = get_db()
    return issue(db, request, verify(db, request, payload, "SIGNIN"), "SIGNIN")


class ResetRequest(SigninRequest):
    new_password: str = Field(min_length=8, max_length=72)

    @field_validator("new_password")
    @classmethod
    def validate_new_password(cls, value):
        return SignupRequest.password_limit(value)


@app.post("/reset-password")
def reset_password(payload: ResetRequest, request: Request):
    db = get_db()
    row = verify(db, request, payload, "PASSWORD_RESET")
    clear_failures(db[LOGIN_LOCKOUTS], login_lockout_key("signin", payload.email))
    if payload.password == payload.new_password:
        raise HTTPException(422, "Choose a different password.")
    hashed = bcrypt.hashpw(payload.new_password.encode(), bcrypt.gensalt()).decode()
    db[USERS].update_one(
        {"id": row["id"]},
        {"$set": {"password_hash": hashed, "updated_at": utcnow()}},
    )
    db[AUTH_SESSIONS].update_many(
        {"user_id": row["id"], "revoked_at": None},
        {"$set": {"revoked_at": utcnow()}},
    )
    audit(db, request, row, payload.email, "PASSWORD_RESET")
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
    db = get_db()
    row = db[USERS].find_one({"id": user_id})
    active = db[AUTH_SESSIONS].find_one({
        "id": str(session_id),
        "user_id": user_id,
        "revoked_at": None,
        "expires_at": {"$gt": utcnow()},
    })
    if not row or not active or not row.get("is_active"):
        raise HTTPException(401, "Please sign in again.")
    row["session_id"] = active["id"]
    return row


@app.get("/me")
def me(row=Depends(session)):
    return public_user(row)


@app.post("/logout")
def logout(request: Request, row=Depends(session)):
    db = get_db()
    changed = db[AUTH_SESSIONS].update_one(
        {"id": row["session_id"], "revoked_at": None},
        {"$set": {"revoked_at": utcnow()}},
    )
    if changed.modified_count:
        audit(db, request, row, row["email"], "LOGOUT")
    return {"ok": True}


class HelpRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    contact_via: Literal["phone","email"]


@app.post("/password-help", status_code=202)
def password_help(payload: HelpRequest):
    # Use only verified staff workflows to act on requests. Never reset here.
    db = get_db()
    row = db[USERS].find_one({"email": payload.email.strip().lower(), "is_active": True})
    if row:
        cutoff = utcnow() - timedelta(minutes=15)
        recent = db[PASSWORD_HELP_REQUESTS].find_one({
            "user_id": row["id"],
            "requested_at": {"$gt": cutoff},
        })
        if not recent:
            request_id = next_id(db, PASSWORD_HELP_REQUESTS)
            db[PASSWORD_HELP_REQUESTS].insert_one({
                "id": request_id,
                "user_id": row["id"],
                "contact_via": payload.contact_via,
                "requested_at": utcnow(),
            })
            notify_telegram("PASSWORD_HELP", {},
                f"Password help #{request_id} · student #{row['id']} · contact by {payload.contact_via}")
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
    visibility: Literal["PUBLIC", "PRIVATE"] | None = None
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
    "visibility": "visibility",
}


@app.get("/profile")
def profile(row=Depends(session)):
    return public_user(row)


@app.get("/profile/changes")
def profile_changes(row=Depends(session)):
    rows = get_db()[PROFILE_CHANGES].find(
        {"user_id": row["id"]}, {"_id": 0}
    ).sort("changed_at", -1).limit(30)
    return {
        "items": [
            {
                "field": item["field"],
                "oldValue": item.get("old_value"),
                "newValue": item.get("new_value"),
                "changedBy": item["changed_by"],
                "changedAt": item["changed_at"].isoformat(),
            }
            for item in rows
        ]
    }


@app.get("/directory")
def public_student_directory(row=Depends(session)):
    """List only students who opted into public profile visibility."""
    users = get_db()[USERS].find(
        {
            "is_active": True,
            "visibility": "PUBLIC",
            "id": {"$ne": row["id"]},
        },
        {"id": 1, "full_name": 1, "country": 1, "icon": 1},
    ).sort("full_name", 1).limit(100)
    return {
        "items": [
            {
                "id": user["id"],
                "fullName": user.get("full_name", ""),
                "country": user.get("country"),
                "icon": user.get("icon"),
            }
            for user in users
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

    db = get_db()
    if "email" in wanted:
        taken = db[USERS].find_one({"email": wanted["email"], "id": {"$ne": row["id"]}})
        if taken:
            raise HTTPException(409, "An account with this email already exists.")

    now = utcnow()
    ip_address = request.client.host if request.client else None
    user_agent = (request.headers.get("user-agent") or "")[:500] or None
    for column, value in wanted.items():
        db[USERS].update_one(
            {"id": row["id"]},
            {"$set": {column: value, "updated_at": now}},
        )
        db[PROFILE_CHANGES].insert_one({
            "id": next_id(db, PROFILE_CHANGES),
            "user_id": row["id"],
            "field": column,
            "old_value": str(row.get(column)) if row.get(column) is not None else None,
            "new_value": value,
            "changed_by": "STUDENT",
            "ip_address": ip_address,
            "user_agent": user_agent,
            "changed_at": now,
        })

    if payload.new_password:
        hashed = bcrypt.hashpw(payload.new_password.encode(), bcrypt.gensalt()).decode()
        db[USERS].update_one(
            {"id": row["id"]},
            {"$set": {"password_hash": hashed, "updated_at": now}},
        )
        db[AUTH_SESSIONS].update_many(
            {"user_id": row["id"], "revoked_at": None},
            {"$set": {"revoked_at": now}},
        )
        db[PROFILE_CHANGES].insert_one({
            "id": next_id(db, PROFILE_CHANGES),
            "user_id": row["id"],
            "field": "password_hash",
            "old_value": None,
            "new_value": None,
            "changed_by": "STUDENT",
            "ip_address": ip_address,
            "user_agent": user_agent,
            "changed_at": now,
        })

    updated = db[USERS].find_one({"id": row["id"]})

    notify_telegram("PROFILE_UPDATED", {"email": updated["email"]},
                    f"Profile updated · student #{row['id']} · {', '.join(wanted) or 'password'}")
    return public_user(updated)


class CloseAccountRequest(BaseModel):
    password: str = Field(min_length=1, max_length=72)


@app.delete("/account")
def close_account(
    payload: CloseAccountRequest,
    request: Request,
    row=Depends(session),
):
    """Lock a student's account and revoke sessions while retaining history."""
    if not bcrypt.checkpw(payload.password.encode(), row["password_hash"].encode()):
        raise HTTPException(401, "Current password is incorrect.")

    db = get_db()
    now = utcnow()
    db[USERS].update_one(
        {"id": row["id"], "is_active": True},
        {"$set": {
            "is_active": False,
            "visibility": "PRIVATE",
            "closed_at": now,
            "updated_at": now,
        }},
    )
    db[AUTH_SESSIONS].update_many(
        {"user_id": row["id"], "revoked_at": None},
        {"$set": {"revoked_at": now}},
    )
    db[PROFILE_CHANGES].insert_one({
        "id": next_id(db, PROFILE_CHANGES),
        "user_id": row["id"],
        "field": "account_status",
        "old_value": "ACTIVE",
        "new_value": "LOCKED",
        "changed_by": "STUDENT",
        "ip_address": request.client.host if request.client else None,
        "user_agent": (request.headers.get("user-agent") or "")[:500] or None,
        "changed_at": now,
    })
    record_login(
        db,
        user_id=row["id"],
        email=row["email"],
        event="ACCOUNT_CLOSED",
        success=True,
        request=request,
    )
    notify_telegram(
        "ACCOUNT_CLOSED",
        {"email": row["email"]},
        f"Student account locked · #{row['id']}",
    )
    return {"ok": True, "account_status": "LOCKED"}


def provision_admin(email: str, password: str) -> dict[str, Any]:
    """Create the reserved administrator account (raises ValueError if in use)."""
    email = email.strip().lower()
    db = get_db()
    now = utcnow()
    doc = {
        "id": next_id(db, USERS),
        "full_name": "Academy administrator",
        "email": email,
        "role": "ADMIN",
        "password_hash": bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode(),
        "is_active": True,
        "phone_number": None,
        "country": None,
        "education_or_career": None,
        "icon": None,
        "created_at": now,
        "updated_at": now,
    }
    try:
        db[USERS].insert_one(doc)
    except DuplicateKeyError:
        raise ValueError("This email is already registered. No account was changed.")
    return doc
