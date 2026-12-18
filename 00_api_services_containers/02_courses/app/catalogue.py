"""Read-only Phase 3 catalogue backed by MongoDB.

The course documents live in the ``courses`` collection. ``seed_courses.py``
(mounted read-only alongside this app) is the source of truth and is executed
on startup, so the catalogue cannot drift from the database.
"""
from __future__ import annotations

import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException
from pymongo.errors import PyMongoError

from db import get_db


@asynccontextmanager
async def lifespan(app):
    db = get_db()
    from seed_courses import seed_courses

    seed_courses(db)
    yield


app = FastAPI(title="ROM Dynamics Learn — Course Catalogue", root_path="/api/courses", lifespan=lifespan)


def read(slug=None):
    """Return the ``data`` document of each matching course, sorted by slug."""
    try:
        query = {} if slug is None else {"slug": slug}
        cursor = get_db()["courses"].find(query, {"data": 1, "_id": 0})
        if slug is None:
            cursor = cursor.sort("slug", 1)
        return [doc["data"] for doc in cursor]
    except PyMongoError:
        logging.exception("Catalogue database request failed")
        raise HTTPException(503, "Course catalogue is temporarily unavailable.")


@app.get("/health")
def health():
    try:
        get_db()["courses"].find_one()
    except PyMongoError:
        logging.exception("Catalogue database request failed")
        raise HTTPException(503, "Course catalogue is temporarily unavailable.")
    return {"status": "ok", "database": "ok"}


@app.get("/")
def courses():
    return {"items": read()}


@app.get("/{slug}")
def course(slug: str):
    rows = read(slug)
    if not rows:
        raise HTTPException(404, "Course not found.")
    return rows[0]
