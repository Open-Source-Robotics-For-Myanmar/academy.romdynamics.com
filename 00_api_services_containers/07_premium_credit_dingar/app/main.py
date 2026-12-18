import logging
import os
from contextlib import asynccontextmanager
from decimal import Decimal

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException
from pydantic import BaseModel, Field
from pymongo.errors import DuplicateKeyError, PyMongoError

from db import get_db, next_id, utcnow


@asynccontextmanager
async def lifespan(_: FastAPI):
    db = get_db()
    rates = db["wallet_rates"]
    rates.create_index("id", unique=True)
    latest = rates.find_one(sort=[("id", -1)])
    if latest is None:
        rate_id = next_id(db, "wallet_rates")
        try:
            rates.insert_one({
                "id": rate_id,
                "mmk_per_pcd": 5000.0,
                "set_by": None,
                "created_at": utcnow(),
            })
        except DuplicateKeyError:
            # Another service replica initialized the default concurrently.
            pass
    else:
        db["counters"].update_one(
            {"_id": "wallet_rates"},
            {"$max": {"seq": int(latest["id"])}},
            upsert=True,
        )
    yield


app = FastAPI(
    title="Student portal · pcd",
    root_path="/api/pcd",
    lifespan=lifespan,
)


# --- shared authentication dependencies (kept local so each service owns its app) ---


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
        get_db()["wallet_rates"].find_one()
    except PyMongoError:
        logging.exception("PCD database request failed")
        raise HTTPException(503, "PCD service is temporarily unavailable.")
    return {"status": "ok", "service": "pcd"}


class Rate(BaseModel):
    mmk_per_pcd: Decimal = Field(gt=0, max_digits=16, decimal_places=4)


@app.get("/rate")
def current():
    rate = get_db()["wallet_rates"].find_one(
        sort=[("id", -1)],
        projection={"_id": 0, "id": 1, "mmk_per_pcd": 1, "created_at": 1},
    )
    return {"currency": "Premium Credit Dingar", "symbol": "PCD", "rate": rate}


@app.put("/rate")
def set_rate(payload: Rate, actor=Depends(admin)):
    db = get_db()
    rate_id = next_id(db, "wallet_rates")
    rate = {
        "id": rate_id,
        "mmk_per_pcd": float(payload.mmk_per_pcd),
        "set_by": actor["id"],
        "created_at": utcnow(),
    }
    db["wallet_rates"].insert_one(rate)
    notify("PCD_RATE", f"Rate set by admin #{actor['id']} · 1 PCD = {payload.mmk_per_pcd} MMK")
    return {"id": rate_id, "mmk_per_pcd": rate["mmk_per_pcd"], "created_at": rate["created_at"]}
