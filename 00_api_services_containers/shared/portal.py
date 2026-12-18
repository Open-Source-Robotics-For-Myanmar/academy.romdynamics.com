"""Shared dependencies for the student portal APIs (MongoDB version).

The portal services carry their own FastAPI app construction, but this module
is kept mounted for the HTTP helpers and as a compatibility import for older
deployments. ``db`` now returns a pymongo database instead of a SQL connection.
"""
import logging
import os

import httpx
from fastapi import FastAPI, Header, HTTPException

from db import get_db


def db():
    """Return the student MongoDB database (same call site as before)."""
    return get_db()


def service(name, table):
    """Build a portal app whose health check reads one collection document."""
    app = FastAPI(title=f"Student portal · {name}", root_path=f"/api/{name}")

    @app.get("/health")
    def health():
        get_db()[table].find_one({}, {"_id": 1})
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
