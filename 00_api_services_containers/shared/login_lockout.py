"""Persistent, exponential login cooldowns shared by student/admin auth APIs."""
from __future__ import annotations

import math
from datetime import timedelta

from pymongo import ReturnDocument

from db import utcnow

START_AFTER_FAILURES = 3
BASE_DELAY_SECONDS = 60
MAX_DELAY_SECONDS = 90 * 24 * 60 * 60


def _key(identity: str) -> str:
    return identity.strip().lower()


def delay_for_failures(failures: int) -> int:
    """3rd bad password: 1 minute; each later one doubles, capped at 90 days."""
    if failures < START_AFTER_FAILURES:
        return 0
    exponent = min(failures - START_AFTER_FAILURES, 32)
    return min(MAX_DELAY_SECONDS, BASE_DELAY_SECONDS * (2**exponent))


def remaining_seconds(collection, identity: str) -> int:
    record = collection.find_one({"_id": _key(identity)}, {"locked_until": 1})
    locked_until = record.get("locked_until") if record else None
    if locked_until is None:
        return 0
    remaining = (locked_until - utcnow()).total_seconds()
    return max(0, math.ceil(remaining))


def record_failure(collection, identity: str) -> int:
    """Increment a failed-password streak and set/return its new delay."""
    now = utcnow()
    record = collection.find_one_and_update(
        {"_id": _key(identity)},
        {
            "$inc": {"failed_attempts": 1},
            "$set": {"last_failed_at": now},
            "$setOnInsert": {"created_at": now},
        },
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    delay = delay_for_failures(int(record["failed_attempts"]))
    if delay:
        collection.update_one(
            {"_id": _key(identity)},
            {"$set": {"locked_until": now + timedelta(seconds=delay)}},
        )
    return delay


def clear_failures(collection, identity: str) -> None:
    """A successful authentication resets the failed-password streak."""
    collection.delete_one({"_id": _key(identity)})
