"""Common dependencies for checkout, wallet and PCD services."""
import logging
import os

import httpx
import psycopg
from fastapi import Depends, FastAPI, Header, HTTPException
from psycopg.rows import dict_row


def db():
    return psycopg.connect(os.environ["DATABASE_URL"], row_factory=dict_row)


def service(name, table):
    app = FastAPI(title=f"Student portal · {name}", root_path=f"/api/{name}")

    @app.get("/health")
    def health():
        with db() as conn:
            conn.execute(f'SELECT 1 FROM "{table}" LIMIT 1')
        return {"status": "ok", "service": name}
    return app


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


def admin(user=Depends(student)):
    if user["role"] != "ADMIN":
        raise HTTPException(403, "Administrator access required.")
    return user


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
