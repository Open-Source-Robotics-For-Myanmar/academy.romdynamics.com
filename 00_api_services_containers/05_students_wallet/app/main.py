import logging
import os
from contextlib import asynccontextmanager
from typing import Literal
from uuid import UUID

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException
from pymongo import ReturnDocument
from pydantic import BaseModel
from pymongo.errors import PyMongoError

from db import get_db, next_id, utcnow


@asynccontextmanager
async def lifespan(_: FastAPI):
    db = get_db()
    db["wallets"].create_index("payment_id", unique=True)
    yield


app = FastAPI(title="Student portal · wallet", root_path="/api/wallet", lifespan=lifespan)


# --- shared authentication dependencies (kept local so each service owns its app) ---


def student(authorization: str | None = Header(None)):
    if not authorization:
        raise HTTPException(401, "Sign in to continue.")
    try:
        response = httpx.get("http://03_user_authentication:8000/me",
                             headers={"Authorization": authorization}, timeout=4)
    except httpx.HTTPError:
        raise HTTPException(503, "Account service unavailable.")
    if response.status_code != 200:
        raise HTTPException(401 if response.status_code == 401 else 503, "Please sign in again.")
    return response.json()


def admin(authorization: str | None = Header(None)):
    """Accept a portal admin token or the dedicated admin-console token."""
    if not authorization:
        raise HTTPException(401, "Sign in to continue.")
    headers = {"Authorization": authorization}
    try:
        with httpx.Client(timeout=4) as client:
            response = client.get("http://03_user_authentication:8000/me", headers=headers)
            if response.status_code == 200:
                user = response.json()
                if user.get("role") == "ADMIN":
                    return user
                raise HTTPException(403, "Administrator access required.")
            if response.status_code != 401:
                raise HTTPException(503, "Account service unavailable.")
            response = client.get(
                f"{os.getenv('ADMIN_AUTH_SERVICE_URL', 'http://11_admin_authentication:8000')}/me",
                headers=headers,
            )
    except httpx.HTTPError:
        raise HTTPException(503, "Account service unavailable.")
    if response.status_code == 200:
        return response.json()
    raise HTTPException(401 if response.status_code == 401 else 503, "Please sign in again.")


def notify(event, message):
    try:
        response = httpx.post("http://08_telegram_bot_monitoring_api_logs:8000/notify",
                              json={"event": event, "message": message}, timeout=6)
        if response.is_success:
            return True
    except httpx.HTTPError:
        pass
    logging.warning("Telegram delivery failed for %s", event)
    return False


@app.get("/health")
def health():
    try:
        get_db()["wallets"].find_one()
    except PyMongoError:
        logging.exception("Wallet database request failed")
        raise HTTPException(503, "Wallet service is temporarily unavailable.")
    return {"status": "ok", "service": "wallet"}


@app.get("/")
def wallet(user=Depends(student)):
    db = get_db()
    payments = db["course_payments"].find(
        {"user_id": user["id"], "status": {"$ne": "DRAFT"}},
    ).sort("submitted_at", -1)
    rows = []
    for payment in payments:
        # LEFT JOIN equivalent: one wallet document per payment id.
        pid = payment.get("id") or str(payment["_id"])
        credited = db["wallets"].find_one({"payment_id": pid})
        rows.append({
            "id": pid,
            "course_title": payment["course_title"],
            "amount_mmk": payment["amount_mmk"],
            "status": payment["status"],
            "pcd": payment["pcd"],
            "submitted_at": payment["submitted_at"],
            "credited_at": credited["created_at"] if credited else None,
            "credited": credited["pcd"] if credited else None,
        })
    return {"symbol": "PCD", "balance": sum(row["credited"] or 0 for row in rows),
            "transactions": rows}


class Review(BaseModel):
    decision: Literal["APPROVED", "REJECTED"]
    telegram_user_id: int | None = None


@app.post("/reviews/{payment_id}")
def review(payment_id: UUID, payload: Review, actor=Depends(admin)):
    return decide(payment_id, payload.decision, actor["id"], None)


@app.post("/internal/telegram/{payment_id}", include_in_schema=False)
def telegram(payment_id: UUID, payload: Review):
    admin_chat_ids = [v.strip() for v in
                      os.getenv("TELEGRAM_ADMIN_USER_CHAT_ID", "").split(",") if v.strip()]
    if not admin_chat_ids:
        raise HTTPException(403)
    if payload.telegram_user_id is not None and str(payload.telegram_user_id) not in admin_chat_ids:
        raise HTTPException(403)
    telegram_id = payload.telegram_user_id or int(admin_chat_ids[0])
    return decide(payment_id, payload.decision, None, telegram_id)


def _find_payment(db, pid):
    return db["course_payments"].find_one({"_id": pid}) or db["course_payments"].find_one({"id": pid})


def decide(payment_id, decision, admin_id, telegram_id):
    db = get_db()
    pid = str(payment_id)
    payment = _find_payment(db, pid)
    if not payment or payment.get("status") == "DRAFT":
        raise HTTPException(404, "Payment not found.")
    if payment.get("user_id") == admin_id:
        raise HTTPException(403, "You cannot review your own payment.")
    if payment["status"] != "PENDING":
        if payment["status"] == decision:
            return {"status": payment["status"]}
        raise HTTPException(409, "Already reviewed.")

    # Atomic PENDING -> decision transition serializes competing approvals.
    key = {"_id": pid} if payment.get("_id") == pid else {"id": pid}
    updated = db["course_payments"].find_one_and_update(
        dict(key, status="PENDING"),
        {"$set": {"status": decision}},
        return_document=ReturnDocument.AFTER,
    )
    if updated is None:
        current = _find_payment(db, pid)
        if current and current.get("status") == decision:
            return {"status": decision}
        raise HTTPException(409, "Already reviewed.")

    db["payment_approvals"].insert_one({
        "payment_id": pid,
        "admin_id": admin_id,
        "telegram_user_id": telegram_id,
        "decision": decision,
        "reviewed_at": utcnow(),
    })
    if decision == "APPROVED":
        db["wallets"].update_one(
            {"payment_id": pid},
            {"$setOnInsert": {
                "payment_id": pid,
                "user_id": payment["user_id"],
                "pcd": payment.get("pcd") or 0,
                "created_at": utcnow(),
            }},
            upsert=True,
        )
    notify("PAYMENT_" + decision,
           f"Payment {payment_id} · {decision} by admin #{admin_id or telegram_id}")
    return {"status": decision}
