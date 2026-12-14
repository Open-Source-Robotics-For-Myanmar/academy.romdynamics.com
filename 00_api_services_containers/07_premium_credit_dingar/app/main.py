from decimal import Decimal

from fastapi import Depends
from pydantic import BaseModel, Field
from portal import admin, db, notify, service

app = service("pcd", "07_student_wallet_currency")


class Rate(BaseModel):
    mmk_per_pcd: Decimal = Field(gt=0, max_digits=16, decimal_places=4)


@app.get("/rate")
def current():
    with db() as conn:
        rate = conn.execute('''SELECT id,mmk_per_pcd,created_at FROM "07_student_wallet_currency"
                               ORDER BY id DESC LIMIT 1''').fetchone()
    return {"currency": "Premium Credit Dingar", "symbol": "PCD", "rate": rate}


@app.put("/rate")
def set_rate(payload: Rate, actor=Depends(admin)):
    with db() as conn:
        rate = conn.execute('''INSERT INTO "07_student_wallet_currency"(mmk_per_pcd,set_by)
                               VALUES (%s,%s) RETURNING id,mmk_per_pcd,created_at''',
                            (payload.mmk_per_pcd, actor["id"])).fetchone()
    notify("PCD_RATE", f"Rate set by admin #{actor['id']} · 1 PCD = {payload.mmk_per_pcd} MMK")
    return rate
