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
    db["notifications"].create_index([("user_id", 1), ("created_at", -1)])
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
        if payment.get("status") == "APPROVED":
            # Repair a previously interrupted approval before computing PCD.
            _ensure_credit(db, payment, pid)
            _ensure_notification(db, payment, pid, "APPROVED")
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


@app.get("/learning")
def my_learning(user=Depends(student)):
    db = get_db()
    payments = list(db["course_payments"].find({
        "user_id": user["id"],
        "status": {"$in": ["APPROVED", "PENDING"]},
    }).sort("submitted_at", -1))
    items = []
    pending = []
    seen_approved = set()
    seen_pending = set()
    for payment in payments:
        slug = payment.get("course_slug")
        if not slug:
            continue
        pid = payment.get("id") or str(payment["_id"])
        course = db["courses"].find_one({"slug": slug}, {"data": 1})
        data = (course or {}).get("data") or {}
        outline = data.get("outline") or {}
        title = data.get("title") or payment.get("course_title") or slug
        if payment.get("status") == "PENDING":
            if slug not in seen_pending and slug not in seen_approved:
                pending.append({
                    "slug": slug,
                    "title": title,
                    "submitted_at": payment.get("submitted_at"),
                })
                seen_pending.add(slug)
            continue
        if slug in seen_approved:
            continue
        pending = [item for item in pending if item["slug"] != slug]
        _ensure_credit(db, payment, pid)
        _ensure_notification(db, payment, pid, "APPROVED")
        seen_approved.add(slug)
        approval = db["payment_approvals"].find_one({"payment_id": pid})
        items.append({
            "slug": slug,
            "course_id": data.get("course_id", ""),
            "title": data.get("title") or payment.get("course_title") or slug,
            "summary": data.get("summary", ""),
            "category": data.get("category", ""),
            "total_videos": outline.get("total_videos", 0),
            "sections": outline.get("sections", []),
            "approved_at": (
                approval.get("reviewed_at") if approval
                else payment.get("submitted_at")
            ),
        })
    return {
        "items": items,
        "pending": pending,
        "owned_slugs": sorted(seen_approved | seen_pending),
    }


@app.get("/notifications")
def notifications(user=Depends(student)):
    collection = get_db()["notifications"]
    query = {"user_id": user["id"]}
    items = list(collection.find(query).sort("created_at", -1).limit(30))
    return {
        "unread": collection.count_documents({**query, "read_at": None}),
        "items": [
            {
                "id": item["_id"],
                "type": item.get("type", ""),
                "title": item.get("title", ""),
                "message": item.get("message", ""),
                "created_at": item.get("created_at"),
                "read_at": item.get("read_at"),
            }
            for item in items
        ],
    }


@app.post("/notifications/read-all")
def mark_notifications_read(user=Depends(student)):
    result = get_db()["notifications"].update_many(
        {"user_id": user["id"], "read_at": None},
        {"$set": {"read_at": utcnow()}},
    )
    return {"ok": True, "updated": result.modified_count}


@app.post("/notifications/{notification_id}/read")
def mark_notification_read(notification_id: str, user=Depends(student)):
    result = get_db()["notifications"].update_one(
        {"_id": notification_id, "user_id": user["id"], "read_at": None},
        {"$set": {"read_at": utcnow()}},
    )
    return {"ok": True, "updated": result.modified_count}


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


def _ensure_credit(db, payment, pid):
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


def _ensure_approval(db, pid, decision, admin_id, telegram_id):
    db["payment_approvals"].update_one(
        {"payment_id": pid},
        {"$setOnInsert": {
            "payment_id": pid,
            "admin_id": admin_id,
            "telegram_user_id": telegram_id,
            "decision": decision,
            "reviewed_at": utcnow(),
        }},
        upsert=True,
    )


def _ensure_notification(db, payment, pid, decision):
    approved = decision == "APPROVED"
    db["notifications"].update_one(
        {"_id": f"payment:{pid}"},
        {"$setOnInsert": {
            "user_id": payment["user_id"],
            "type": "PAYMENT_APPROVED" if approved else "PAYMENT_REJECTED",
            "title": "Payment approved" if approved else "Payment not approved",
            "message": (
                f"Your payment for {payment.get('course_title', 'your course')} "
                + ("was approved. It is now in My Learning."
                   if approved else "was not approved. Please contact the academy.")
            ),
            "payment_id": pid,
            "course_slug": payment.get("course_slug"),
            "created_at": utcnow(),
            "read_at": None,
        }},
        upsert=True,
    )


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
            _ensure_approval(db, pid, decision, admin_id, telegram_id)
            if decision == "APPROVED":
                _ensure_credit(db, payment, pid)
            _ensure_notification(db, payment, pid, decision)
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

    _ensure_approval(db, pid, decision, admin_id, telegram_id)
    if decision == "APPROVED":
        _ensure_credit(db, updated, pid)
    _ensure_notification(db, updated, pid, decision)
    notify("PAYMENT_" + decision,
           f"Payment {payment_id} · {decision} by admin #{admin_id or telegram_id}")
    return {"status": decision}
