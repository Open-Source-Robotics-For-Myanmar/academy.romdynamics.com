"""Academy email sender.

SMTP configuration lives in ``13_admin_mongo_database.email_settings`` and is
managed from the admin console (via ``12_admin_managements_api``). Other
internal services can call ``POST /send`` to deliver mail through the saved
MXroute (or other SMTP) settings.
"""

from __future__ import annotations

import logging
from contextlib import asynccontextmanager
from typing import Any

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field, field_validator

from app.mailer import is_configured, public_settings, send_email, valid_email
from app.settings import admin_db, ensure_settings, load_settings

logger = logging.getLogger("email-sender")
logging.basicConfig(level=logging.INFO)


@asynccontextmanager
async def lifespan(_: FastAPI):
    try:
        ensure_settings(admin_db())
    except Exception:
        logger.warning("Email settings could not be initialised yet", exc_info=True)
    yield


app = FastAPI(
    title="ROM Dynamics Learn — email sender",
    root_path="/api/email",
    lifespan=lifespan,
)


class SendRequest(BaseModel):
    to: list[str] = Field(min_length=1, max_length=50)
    subject: str = Field(min_length=1, max_length=200)
    text: str = Field(default="", max_length=100_000)
    html: str | None = Field(default=None, max_length=200_000)

    @field_validator("to", mode="before")
    @classmethod
    def single_recipient(cls, value: Any):
        if isinstance(value, str):
            return [value]
        return value

    @field_validator("to")
    @classmethod
    def valid_recipients(cls, value: list[str]):
        cleaned = []
        for raw in value:
            email = str(raw or "").strip()
            if not valid_email(email):
                raise ValueError("Enter a valid email address.")
            cleaned.append(email)
        if not cleaned:
            raise ValueError("At least one recipient is required.")
        return cleaned


@app.get("/health")
def health():
    try:
        db = admin_db()
        db.command("ping")
        settings = ensure_settings(db)
        return {
            "status": "ok",
            "service": "email-sender",
            "configured": is_configured(settings),
        }
    except Exception:
        raise HTTPException(503, "Email database unavailable.")


@app.get("/status")
def status():
    try:
        settings = load_settings()
    except Exception:
        raise HTTPException(503, "Email settings are unavailable.")
    return public_settings(settings)


@app.post("/send")
def send(payload: SendRequest):
    if not payload.text.strip() and not (payload.html or "").strip():
        raise HTTPException(422, "Email needs text or HTML content.")
    try:
        settings = load_settings()
    except Exception:
        raise HTTPException(503, "Email settings are unavailable.")
    if not is_configured(settings):
        raise HTTPException(503, "Email sender is not configured.")

    try:
        return send_email(
            settings,
            to=payload.to,
            subject=payload.subject,
            text=payload.text,
            html=payload.html,
        )
    except Exception as exc:
        logger.warning("SMTP delivery failed (%s)", type(exc).__name__)
        raise HTTPException(
            502, "Email could not be sent. Check the SMTP settings."
        )
