"""Telegram notification service.

This service is intentionally separate from authentication: authentication only
calls POST /notify, and this service owns the Telegram Bot API call.
"""

from __future__ import annotations

import asyncio
import base64
import json
from contextlib import asynccontextmanager, suppress
from uuid import UUID
import logging
import os
from typing import Any

import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

logger = logging.getLogger("telegram")
logging.basicConfig(level=logging.INFO)
logging.getLogger("httpx").setLevel(logging.WARNING)

TELEGRAM_BOT_TOKEN = os.environ.get("TELEGRAM_BOT_TOKEN", "")
TELEGRAM_CHAT_ID = os.environ.get("TELEGRAM_CHAT_ID", "")
TELEGRAM_API_BASE = os.environ.get("TELEGRAM_API_BASE", "https://api.telegram.org").rstrip("/")

ADMIN = os.getenv("TELEGRAM_ADMIN_USER_ID", "")
SECRET = os.getenv("TELEGRAM_REVIEW_SECRET", "")
BOT = f"{TELEGRAM_API_BASE}/bot{TELEGRAM_BOT_TOKEN}"
REVIEWS = bool(ADMIN and SECRET and TELEGRAM_BOT_TOKEN)


@asynccontextmanager
async def lifespan(app):
    task = asyncio.create_task(poll()) if REVIEWS else None
    try:
        yield
    finally:
        if task:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task


app = FastAPI(title="Telegram notifications", lifespan=lifespan)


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
        "reviews": REVIEWS,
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
        logger.warning("Telegram API request failed")
        raise HTTPException(status_code=502, detail="Telegram API request failed.") from exc

    if response.status_code >= 400 or not response.json().get("ok"):
        logger.warning("Telegram API error: %s", response.status_code)
        raise HTTPException(status_code=502, detail="Telegram API rejected the notification.")

    data = response.json()
    return {
        "ok": True,
        "event": payload.event,
        "message_id": data.get("result", {}).get("message_id"),
    }


class Payment(BaseModel):
    id: UUID
    message: str = Field(max_length=1024)
    image: str


@app.post("/payment")
def payment(payload: Payment):
    if not REVIEWS:
        return notify(NotifyRequest(event="PAYMENT_PENDING", message=payload.message))
    keyboard = {"inline_keyboard": [[
        {"text": "Approve", "callback_data": f"APPROVED:{payload.id}"},
        {"text": "Reject", "callback_data": f"REJECTED:{payload.id}"},
    ]]}
    try:
        response = httpx.post(f"{BOT}/sendPhoto",
            data={"chat_id": ADMIN, "caption": payload.message,
                  "reply_markup": json.dumps(keyboard)},
            files={"photo": ("receipt.jpg", base64.b64decode(payload.image), "image/jpeg")},
            timeout=10)
        if response.is_success and response.json().get("ok"):
            return {"ok": True}
    except (ValueError, httpx.HTTPError):
        pass
    raise HTTPException(502, "Payment notification failed.")


async def handle_callback(client, query):
    message = query.get("message", {})
    allowed = (str(query["from"]["id"]) == ADMIN and
               str(message.get("chat", {}).get("id")) == ADMIN)
    text = "Not authorized."
    if allowed:
        action, _, value = query.get("data", "").partition(":")
        if action not in ("APPROVED", "REJECTED"):
            return
        payment_id = UUID(value)
        result = await client.post(
            f"http://05_students_wallet:8000/internal/telegram/{payment_id}",
            headers={"X-Review-Secret": SECRET}, json={"decision": action})
        if result.status_code >= 500:
            result.raise_for_status()
        text = action if result.is_success else "Review unavailable or already completed."
        if result.is_success:
            await client.post(f"{BOT}/editMessageReplyMarkup", json={
                "chat_id": ADMIN, "message_id": message["message_id"],
                "reply_markup": {"inline_keyboard": []}})
    await client.post(f"{BOT}/answerCallbackQuery",
                      json={"callback_query_id": query["id"], "text": text})


async def poll():
    offset = 0
    async with httpx.AsyncClient(timeout=35) as client:
        while True:
            try:
                response = await client.post(f"{BOT}/getUpdates", json={
                    "allowed_updates": ["callback_query"], "timeout": 25, "offset": offset})
                response.raise_for_status()
                for update in response.json()["result"]:
                    if "callback_query" in update:
                        try:
                            await handle_callback(client, update["callback_query"])
                        except (KeyError, ValueError, TypeError):
                            logger.warning("Ignored malformed callback")
                    offset = update["update_id"] + 1
                await asyncio.sleep(.5)
            except (httpx.HTTPError, ValueError, KeyError, TypeError):
                logger.warning("Telegram polling unavailable, retrying")
                await asyncio.sleep(5)
