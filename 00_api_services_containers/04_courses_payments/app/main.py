"""Only an authenticated course quote can receive a payment receipt."""
import base64
import binascii
import io
import logging
import os
from pathlib import Path
from uuid import UUID, uuid4

import httpx
from fastapi import Depends, HTTPException
from fastapi.responses import FileResponse
from PIL import Image
from psycopg.errors import UniqueViolation
from psycopg.types.json import Jsonb
from pydantic import BaseModel, ConfigDict, Field

from portal import admin, db, service, student

app = service("payments", "04_courses_payment_table")
DESTINATIONS = [Path("payments_info") / name for name in
                ("AYABanking_KBZPay.jpg", "ROM_Robotics_MMQR.jpg")]
STORAGE = Path("assets_storage")
MAX_BYTES = 5 * 1024 * 1024


class Selection(BaseModel):
    model_config = ConfigDict(extra="forbid")
    course_slug: str = Field(min_length=1, max_length=150)
    fee_index: int = Field(ge=0)


@app.post("/checkout", status_code=201)
def checkout(selection: Selection, user=Depends(student)):
    with db() as conn:
        row = conn.execute('SELECT data FROM "02_course_table" WHERE slug=%s',
                           (selection.course_slug,)).fetchone()
        if not row:
            raise HTTPException(404, "Course not found.")
        course = row["data"]
        if course.get("availability") not in ("contact_to_confirm", "open"):
            raise HTTPException(409, "This course is not accepting payments.")
        fees = course.get("fees", [])
        if selection.fee_index >= len(fees):
            raise HTTPException(422, "Select a listed course fee.")
        fee = fees[selection.fee_index]
        amount = fee["amount"]
        if not all(p.is_file() for p in DESTINATIONS):
            raise HTTPException(503, "Payment information is unavailable.")
        quote = conn.execute('''
            INSERT INTO "04_courses_payment_table"
                (user_id,course_slug,course_title,fee,amount_mmk,rate_id,pcd)
            SELECT %s,%s,%s,%s,%s,id,round(%s / mmk_per_pcd,4)
            FROM "07_student_wallet_currency" ORDER BY id DESC LIMIT 1
            RETURNING id,course_title,fee,amount_mmk,pcd,rate_id
        ''', (user["id"],selection.course_slug,course["title"],Jsonb(fee),amount,amount)).fetchone()
        if not quote:
            raise HTTPException(503, "PCD rate is unavailable.")
        quote["mmk_per_pcd"] = conn.execute(
            'SELECT mmk_per_pcd FROM "07_student_wallet_currency" WHERE id=%s',
            (quote["rate_id"],)).fetchone()["mmk_per_pcd"]
        return quote


def draft(conn, payment_id, user):
    row = conn.execute('''SELECT * FROM "04_courses_payment_table"
                          WHERE id=%s AND user_id=%s AND status='DRAFT' FOR UPDATE''',
                       (payment_id,user["id"])).fetchone()
    if not row:
        raise HTTPException(404, "Select a course to start checkout.")
    return row


@app.get("/{payment_id}/info/{index}")
def payment_info(payment_id: UUID, index: int, user=Depends(student)):
    with db() as conn:
        draft(conn, payment_id, user)
    if index not in (0,1):
        raise HTTPException(404)
    return FileResponse(DESTINATIONS[index], headers={"Cache-Control":"private, no-store"})


class Receipt(BaseModel):
    model_config = ConfigDict(extra="forbid")
    transaction_id: str = Field(pattern=r"^[A-Za-z0-9._/-]{3,100}$")
    screenshot: str = Field(min_length=4, max_length=7_000_000)


def decode_image(encoded):
    try:
        raw = base64.b64decode(encoded, validate=True)
        if len(raw) > MAX_BYTES:
            raise HTTPException(413, "Choose an image up to 5 MB.")
        with Image.open(io.BytesIO(raw), formats=["PNG","JPEG"]) as image:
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
    try:
        with db() as conn:
            payment = draft(conn, payment_id, user)
            conn.execute('''UPDATE "04_courses_payment_table"
                            SET transaction_id=%s,screenshot_path=%s,status='PENDING',submitted_at=now()
                            WHERE id=%s''', (receipt.transaction_id,path.name,payment_id))
            with os.fdopen(os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "wb") as file:
                file.write(image)
    except UniqueViolation:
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
    return {"status":"PENDING", "notified":delivered}


@app.get("/pending")
def pending(actor=Depends(admin)):
    with db() as conn:
        rows = conn.execute('''SELECT id,user_id,course_title,amount_mmk,fee,pcd,transaction_id,submitted_at
                               FROM "04_courses_payment_table" WHERE status='PENDING'
                               ORDER BY submitted_at''').fetchall()
    return {"items": rows}


@app.get("/{payment_id}/receipt")
def receipt(payment_id: UUID, actor=Depends(admin)):
    with db() as conn:
        row = conn.execute('SELECT screenshot_path FROM "04_courses_payment_table" WHERE id=%s',
                           (payment_id,)).fetchone()
    if not row or not row["screenshot_path"]:
        raise HTTPException(404)
    return FileResponse(STORAGE / Path(row["screenshot_path"]).name,
                        headers={"Cache-Control":"private, no-store"})
