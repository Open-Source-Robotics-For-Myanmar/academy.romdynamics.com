"""Create or reset the single administrator account from the environment.

Run with: docker compose exec 11_admin_authentication python -m app.provision

This module is deliberately self-contained: the deploy script also runs it in
a one-off container without the compose mounts, so it opens its own client.
"""
import getpass
import os
import sys
from datetime import datetime, timezone

import bcrypt
from pymongo import MongoClient


def provision() -> None:
    email = os.getenv("ADMIN_EMAIL", "").strip().lower()
    if not email:
        sys.exit("Configure ADMIN_EMAIL first.")
    password = (
        getpass.getpass("New administrator password: ")
        if sys.stdin.isatty()
        else sys.stdin.readline().rstrip("\n")
    )
    if not 12 <= len(password.encode()) <= 72:
        sys.exit("Use 12 to 72 bytes for the administrator password.")
    uri = os.environ["ADMIN_DATABASE_URL"]
    client = MongoClient(uri, serverSelectionTimeoutMS=5000, tz_aware=True)
    db = client[uri.rstrip("/").split("/")[-1].split("?")[0]]
    now = datetime.now(timezone.utc)
    counter = db["counters"].find_one_and_update(
        {"_id": "admins"}, {"$inc": {"seq": 1}}, upsert=True, return_document=True
    )
    db["admins"].update_one(
        {"email": email},
        {
            "$set": {
                "password_hash": bcrypt.hashpw(password.encode(), bcrypt.gensalt()).decode(),
                "updated_at": now,
            },
            "$setOnInsert": {
                "id": int(counter["seq"]),
                "email": email,
                "full_name": "Administrator",
                "is_active": True,
                "created_at": now,
            },
        },
        upsert=True,
    )
    db["admin_sessions"].update_many(
        {"revoked_at": None}, {"$set": {"revoked_at": now}}
    )
    db["admin_login_lockouts"].delete_one({"_id": email})
    print("Administrator account ready; all sessions were revoked.")


if __name__ == "__main__":
    provision()
