import os
from uuid import UUID
from typing import Literal

from fastapi import Depends, HTTPException
from pydantic import BaseModel
from portal import admin, db, notify, service, student

app = service("wallet", "06_student_wallet_table")


@app.get("/")
def wallet(user=Depends(student)):
    with db() as conn:
        rows = conn.execute('''
            SELECT p.id,p.course_title,p.amount_mmk,p.status,p.pcd,p.submitted_at,
                   w.created_at AS credited_at,w.pcd AS credited
            FROM "04_courses_payment_table" p
            LEFT JOIN "06_student_wallet_table" w ON p.id=w.payment_id
            WHERE p.user_id=%s AND p.status <> 'DRAFT' ORDER BY p.submitted_at DESC
        ''', (user["id"],)).fetchall()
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


def decide(payment_id, decision, admin_id, telegram_id):
    # A row lock serializes competing approvals. Audit, decision and ledger commit together.
    with db() as conn:
        payment = conn.execute('''SELECT * FROM "04_courses_payment_table"
                                  WHERE id=%s FOR UPDATE''', (payment_id,)).fetchone()
        if not payment or payment["status"] == "DRAFT":
            raise HTTPException(404, "Payment not found.")
        if payment["user_id"] == admin_id:
            raise HTTPException(403, "You cannot review your own payment.")
        if payment["status"] != "PENDING":
            if payment["status"] == decision:
                return {"status": payment["status"]}
            raise HTTPException(409, "Already reviewed.")
        conn.execute('''INSERT INTO "05_admin_payment_approval_table"(payment_id,admin_id,telegram_user_id,decision)
                        VALUES (%s,%s,%s,%s)''', (payment_id, admin_id, telegram_id, decision))
        conn.execute('UPDATE "04_courses_payment_table" SET status=%s WHERE id=%s',
                     (decision, payment_id))
        if decision == "APPROVED":
            conn.execute('''INSERT INTO "06_student_wallet_table"(payment_id,user_id,pcd)
                            SELECT id,user_id,pcd FROM "04_courses_payment_table" WHERE id=%s''',
                         (payment_id,))
    notify("PAYMENT_" + decision,
           f"Payment {payment_id} · {decision} by admin #{admin_id or telegram_id}")
    return {"status": decision}
