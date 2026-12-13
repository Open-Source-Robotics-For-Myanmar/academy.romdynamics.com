"""Read-only Phase 3 catalogue.

The course documents are read from Postgres. ``table.sql`` in the PostgreSQL
design directory is the source of truth and is executed on startup, so the
catalogue cannot drift from the database.
"""
from __future__ import annotations

import logging
import os
from contextlib import asynccontextmanager
from pathlib import Path

import psycopg
from fastapi import FastAPI, HTTPException
from psycopg.rows import dict_row


DATABASE_URL = os.environ["DATABASE_URL"]
TABLE_SQL = Path(os.getenv("COURSE_TABLE_SQL", "/app/table.sql"))


@asynccontextmanager
async def lifespan(app):
    with psycopg.connect(DATABASE_URL, row_factory=dict_row) as conn:
        conn.execute(
            '''
            CREATE TABLE IF NOT EXISTS "02_course_table" (
                slug text PRIMARY KEY,
                data jsonb NOT NULL,
                created_at timestamptz NOT NULL DEFAULT now()
            )
            '''
        )
        if TABLE_SQL.exists():
            conn.execute(TABLE_SQL.read_text(encoding="utf-8"))
        else:
            logging.warning("Course table SQL not found at %s", TABLE_SQL)
    yield


app = FastAPI(title="ROM Dynamics Learn — Course Catalogue", root_path="/api/courses", lifespan=lifespan)


def read(sql, params=()):
    try:
        with psycopg.connect(DATABASE_URL, row_factory=dict_row) as conn:
            return conn.execute(sql, params).fetchall()
    except psycopg.Error:
        logging.exception("Catalogue database request failed")
        raise HTTPException(503, "Course catalogue is temporarily unavailable.")


@app.get("/health")
def health():
    read('SELECT 1 FROM "02_course_table" LIMIT 1')
    return {"status": "ok", "database": "ok"}


@app.get("/")
def courses():
    return {"items": [row["data"] for row in read('SELECT data FROM "02_course_table" ORDER BY slug')]}


@app.get("/{slug}")
def course(slug: str):
    rows = read('SELECT data FROM "02_course_table" WHERE slug = %s', (slug,))
    if not rows:
        raise HTTPException(404, "Course not found.")
    return rows[0]["data"]
