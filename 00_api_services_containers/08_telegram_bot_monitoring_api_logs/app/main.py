"""Telegram notification service.

This service is intentionally separate from authentication: authentication only
calls POST /notify, and this service owns the Telegram Bot API call.
"""

from __future__ import annotations

import logging
import os
from typing import Any

import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

logger = logging.getLogger("telegram")
logging.basicConfig(level=logging.INFO)

TELEGRAM_BOT_TOKEN = os.environ.get("TELEGRAM_BOT_TOKEN", "")
TELEGRAM_CHAT_ID = os.environ.get("TELEGRAM_CHAT_ID", "")
TELEGRAM_API_BASE = os.environ.get("TELEGRAM_API_BASE", "https://api.telegram.org").rstrip("/")

app = FastAPI(title="ROM Dynamics Learn — telegram-bot", version="0.1.0")


class NotifyRequest(BaseModel):
    event: str = Field(min_length=1, max_length=80)
    user: dict[str, Any] = Field(default_factory=dict)
    message: str = Field(min_length=1, max_length=4096)
    metadata: dict[str, Any] = Field(default_factory=dict)


@app.get("/health")
def health():
    return {
        "status": "ok",
        "service": "telegram-bot",
        "configured": bool(TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID),
    }


@app.post("/notify")
def notify(payload: NotifyRequest):
    if not TELEGRAM_BOT_TOKEN or not TELEGRAM_CHAT_ID:
        raise HTTPException(status_code=503, detail="Telegram is not configured.")

    url = f"{TELEGRAM_API_BASE}/bot{TELEGRAM_BOT_TOKEN}/sendMessage"
    try:
        with httpx.Client(timeout=8.0) as client:
            response = client.post(
                url,
                json={
                    "chat_id": TELEGRAM_CHAT_ID,
                    "text": payload.message,
                    "disable_web_page_preview": True,
                },
            )
    except httpx.HTTPError as exc:
        logger.warning("Telegram API request failed", exc_info=True)
        raise HTTPException(status_code=502, detail="Telegram API request failed.") from exc

    if response.status_code >= 400:
        logger.warning("Telegram API error: %s %s", response.status_code, response.text[:500])
        raise HTTPException(status_code=502, detail="Telegram API rejected the notification.")

    data = response.json()
    return {
        "ok": True,
        "event": payload.event,
        "message_id": data.get("result", {}).get("message_id"),
    }
