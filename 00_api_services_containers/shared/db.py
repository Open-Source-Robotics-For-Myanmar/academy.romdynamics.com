"""MongoDB access shared by the student portal and admin services.

Every service receives this module mounted read-only at ``/app/db.py`` (or
copied into its image for one-off provision runs).  It intentionally exposes
only three helpers so the services never need a pymongo client of their own.
"""
from __future__ import annotations

import os
from functools import lru_cache
from datetime import datetime, timezone
from urllib.parse import urlparse

from pymongo import MongoClient
from pymongo.database import Database


def utcnow() -> datetime:
    """Timezone-aware UTC timestamp used for every stored ``*_at`` field."""
    return datetime.now(timezone.utc)


def get_db(url: str | None = None, *, name: str | None = None,
           env: str = "DATABASE_URL") -> Database:
    """Return the database named in ``url`` (or in the given environment var).

    ``authSource=admin`` belongs in the URI when using the MongoDB image root
    user; this function does not modify the URI.
    """
    uri = url or os.environ[env]
    if name is None:
        path = urlparse(uri).path.lstrip("/").split("?", 1)[0]
        # Trust the database in the URI: the admin URI points at a different
        # database than MONGO_DB, so env defaults must not override it.
        name = path or os.environ.get("MONGO_DB") or "romdynamics"
    return _client(uri)[name]


@lru_cache(maxsize=8)
def _client(uri: str) -> MongoClient:
    """Reuse thread-safe clients instead of leaking one pool per request."""
    return MongoClient(uri, serverSelectionTimeoutMS=5000, tz_aware=True)


def next_id(db: Database, sequence: str) -> int:
    """Return the next monotonic integer for ``sequence``.

    Replaces PostgreSQL ``GENERATED ALWAYS AS IDENTITY`` columns.  The counter
    document lives in the ``counters`` collection and is created on first use.
    """
    doc = db["counters"].find_one_and_update(
        {"_id": sequence},
        {"$inc": {"seq": 1}},
        upsert=True,
        return_document=True,
    )
    return int(doc["seq"])
