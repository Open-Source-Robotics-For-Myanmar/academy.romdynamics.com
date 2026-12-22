"""Only an authenticated course quote can receive a payment receipt."""
import base64
import binascii
import io
import logging
import os
from contextlib import asynccontextmanager
from pathlib import Path
from uuid import UUID, uuid4

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.responses import FileResponse
from PIL import Image
from pydantic import BaseModel, ConfigDict, Field
from pymongo.errors import DuplicateKeyError, PyMongoError

from db import get_db, next_id, utcnow

ACTIVE_STATUSES = ["PENDING", "APPROVED"]
ALREADY_PURCHASED = "This course is already in My Learning or awaiting payment approval."


@asynccontextmanager
async def lifespan(_: FastAPI):
    # Idempotent: protects against two quotes submitting the same transaction id.
    db = get_db()
    db["course_payments"].create_index(
        "transaction_id",
        unique=True,
        # Draft rows have transaction_id=None; only submitted identifiers
        # participate in the unique index.
        partialFilterExpression={"transaction_id": {"$type": "string"}},
    )
    # Older accounts can have multiple approved receipts for one course.
    # Check those explicitly and enforce uniqueness for new submissions
    # atomically, including two drafts submitted from different tabs.
    db["course_payments"].create_index(
        [("user_id", 1), ("course_slug", 1)],
        name="unique_active_course",
        unique=True,
        partialFilterExpression={
            "single_purchase": True,
            "status": {"$in": ACTIVE_STATUSES},
        },
    )
    yield


app = FastAPI(title="Student portal · payments", root_path="/api/payments", lifespan=lifespan)

DESTINATIONS = [Path("payments_info") / name for name in
                ("AYABanking_KBZPay.jpg", "ROM_Robotics_MMQR.jpg")]
STORAGE = Path("assets_storage")
MAX_BYTES = 5 * 1024 * 1024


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


@app.get("/health")
def health():
    try:
        get_db()["course_payments"].find_one()
    except PyMongoError:
        logging.exception("Payments database request failed")
        raise HTTPException(503, "Payment service is temporarily unavailable.")
    return {"status": "ok", "service": "payments"}


class Selection(BaseModel):
    model_config = ConfigDict(extra="forbid")
    course_slug: str = Field(min_length=1, max_length=150)
    fee_index: int = Field(ge=0)


def check_available(db, user_id, slug):
    if db["course_payments"].find_one({
        "user_id": user_id, "course_slug": slug, "status": {"$in": ACTIVE_STATUSES},
    }, {"_id": 1}):
        raise HTTPException(409, ALREADY_PURCHASED)


@app.post("/checkout", status_code=201)
def checkout(selection: Selection, user=Depends(student)):
    db = get_db()
    doc = db["courses"].find_one({"slug": selection.course_slug}, {"data": 1, "_id": 0})
    if not doc:
        raise HTTPException(404, "Course not found.")
    check_available(db, user["id"], selection.course_slug)
    course = doc["data"]
    if course.get("availability") not in ("contact_to_confirm", "open"):
        raise HTTPException(409, "This course is not accepting payments.")
    fees = course.get("fees", [])
    if selection.fee_index >= len(fees):
        raise HTTPException(422, "Select a listed course fee.")
    fee = fees[selection.fee_index]
    amount = fee["amount"]
    if not all(p.is_file() for p in DESTINATIONS):
        raise HTTPException(503, "Payment information is unavailable.")

    rate = db["wallet_rates"].find_one(sort=[("id", -1)])
    if not rate:
        raise HTTPException(503, "PCD rate is unavailable.")
    mmk_per_pcd = float(rate["mmk_per_pcd"])
    pcd = round(float(amount) / mmk_per_pcd, 4)
    payment_id = str(uuid4())

    db["course_payments"].insert_one({
        "_id": payment_id,
        "id": payment_id,
        "user_id": user["id"],
        "course_slug": selection.course_slug,
        "course_title": course["title"],
        "fee": fee,
        "amount_mmk": amount,
        "rate_id": rate["id"],
        "pcd": pcd,
        "status": "DRAFT",
        "transaction_id": None,
        "screenshot_path": None,
        "submitted_at": None,
    })
    return {
        "id": payment_id,
        "course_title": course["title"],
        "fee": fee,
        "amount_mmk": amount,
        "pcd": pcd,
        "rate_id": rate["id"],
        "mmk_per_pcd": mmk_per_pcd,
    }


def draft(db, payment_id, user):
    pid = str(payment_id)
    row = db["course_payments"].find_one({
        "_id": pid, "user_id": user["id"], "status": "DRAFT",
    }) or db["course_payments"].find_one({
        "id": pid, "user_id": user["id"], "status": "DRAFT",
    })
    if not row:
        raise HTTPException(404, "Select a course to start checkout.")
    check_available(db, user["id"], row["course_slug"])
    return row


def payment_key(row, payment_id):
    """Canonical lookup key for a payment (id is stored as a UUID string)."""
    pid = str(payment_id)
    return {"_id": pid} if row.get("_id") == pid else {"id": pid}


@app.get("/{payment_id}/info/{index}")
def payment_info(payment_id: UUID, index: int, user=Depends(student)):
    draft(get_db(), payment_id, user)
    if index not in (0, 1):
        raise HTTPException(404)
    return FileResponse(DESTINATIONS[index], headers={"Cache-Control": "private, no-store"})


class Receipt(BaseModel):
    model_config = ConfigDict(extra="forbid")
    transaction_id: str = Field(pattern=r"^[A-Za-z0-9._/-]{3,100}$")
    screenshot: str = Field(min_length=4, max_length=7_000_000)


def decode_image(encoded):
    try:
        raw = base64.b64decode(encoded, validate=True)
        if len(raw) > MAX_BYTES:
            raise HTTPException(413, "Choose an image up to 5 MB.")
        with Image.open(io.BytesIO(raw), formats=["PNG", "JPEG"]) as image:
            if image.width * image.height > 16_000_000:
                raise HTTPException(422, "Choose a smaller image.")
            image.load()
            output = io.BytesIO()
            image.convert("RGB").save(output, format="JPEG", quality=92)
            return output.getvalue()
    except (ValueError, SyntaxError, OSError, binascii.Error, Image.DecompressionBombError):
        raise HTTPException(422, "Choose a valid PNG or JPEG screenshot.")


@app.post("/{payment_id}/submit")
def submit(payment_id: UUID, receipt: Receipt, user=Depends(student)):
    image = decode_image(receipt.screenshot)
    path = STORAGE / f"{uuid4()}.jpg"
    db = get_db()
    payment = draft(db, payment_id, user)
    try:
        with os.fdopen(os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "wb") as file:
            file.write(image)
        updated = db["course_payments"].update_one(
            {**payment_key(payment, payment_id), "status": "DRAFT", "user_id": user["id"]},
            {"$set": {
                "single_purchase": True,
                "transaction_id": receipt.transaction_id,
                "screenshot_path": path.name,
                "status": "PENDING",
                "submitted_at": utcnow(),
            }},
        )
        if not updated.matched_count:
            raise HTTPException(409, "This payment has already been submitted.")
    except DuplicateKeyError:
        path.unlink(missing_ok=True)
        check_available(db, user["id"], payment["course_slug"])
        raise HTTPException(409, "That transaction ID has already been submitted.")
    except Exception:
        path.unlink(missing_ok=True)
        raise
    message = (f"Payment awaiting approval · {payment_id}\nStudent #{user['id']} · "
               f"{payment['course_title']}\n{payment['fee']['mode']} · {payment['fee']['basis']}\n"
               f"{payment['amount_mmk']} MMK · {payment['pcd']} PCD\n"
               f"Transaction {receipt.transaction_id}\nVerify the transfer before approving.")
    delivered = False
    try:
        response = httpx.post("http://08_telegram_bot_monitoring_api_logs:8000/payment",
                              json={"id": str(payment_id), "message": message,
                                    "image": base64.b64encode(image).decode()}, timeout=12)
        delivered = response.is_success
    except httpx.HTTPError:
        logging.warning("Payment %s needs manual review", payment_id)
    return {"status": "PENDING", "notified": delivered}


@app.get("/pending")
def pending(actor=Depends(admin)):
    rows = list(get_db()["course_payments"].find(
        {"status": "PENDING"},
        {"_id": 0, "id": 1, "user_id": 1, "course_title": 1, "amount_mmk": 1,
         "fee": 1, "pcd": 1, "transaction_id": 1, "submitted_at": 1},
    ).sort("submitted_at", 1))
    return {"items": rows}


@app.get("/{payment_id}/receipt")
def receipt(payment_id: UUID, actor=Depends(admin)):
    db = get_db()
    pid = str(payment_id)
    row = db["course_payments"].find_one(
        {"_id": pid}, {"screenshot_path": 1, "_id": 0})
    if not row:
        row = db["course_payments"].find_one(
            {"id": pid}, {"screenshot_path": 1, "_id": 0})
    if not row or not row["screenshot_path"]:
        raise HTTPException(404)
    return FileResponse(STORAGE / Path(row["screenshot_path"]).name,
                        headers={"Cache-Control": "private, no-store"})
