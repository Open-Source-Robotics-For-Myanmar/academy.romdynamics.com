"""Read-only Phase 2 catalogue. No legacy checkout/admin routes are exposed."""
import json
import logging
import os
from pathlib import Path
from contextlib import asynccontextmanager
import psycopg
from psycopg.rows import dict_row
from psycopg.types.json import Jsonb
from fastapi import FastAPI, HTTPException

DATABASE_URL = os.environ["DATABASE_URL"]

@asynccontextmanager
async def lifespan(app):
    with psycopg.connect(DATABASE_URL) as conn:
        # Additive migration also runs against existing Phase 1 volumes.
        conn.execute('''CREATE TABLE IF NOT EXISTS "02_course_table" (
            slug text PRIMARY KEY, data jsonb NOT NULL,
            created_at timestamptz NOT NULL DEFAULT now())''')
        for item in json.loads(Path(__file__).with_name("catalogue.json").read_text()):
            conn.execute('INSERT INTO "02_course_table" (slug, data) VALUES (%s, %s) ON CONFLICT (slug) DO NOTHING', (item["slug"], Jsonb(item)))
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
