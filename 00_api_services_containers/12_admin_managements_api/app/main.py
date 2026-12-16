"""Administration API: backup, restore and SQL export for both databases.

The student portal database and the private admin database are backed up as
custom-format pg_dump files in a shared volume. Restores replace the contents
of the selected database and must be confirmed explicitly. Backups can be
downloaded as plain ``.sql`` files, including a combined export for ``all``.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal
from urllib.parse import unquote, urlparse

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException, Query
from fastapi.responses import Response
from psycopg import connect
from psycopg.rows import dict_row
from pydantic import BaseModel, Field

app = FastAPI(title="Admin management API", root_path="/api/admin")

BACKUP_DIR = Path(os.getenv("BACKUP_DIR", "/backups"))
AUTH_SERVICE_URL = os.getenv(
    "AUTH_SERVICE_URL", "http://03_user_authentication:8000"
).rstrip("/")

DATABASES = {
    "student": os.getenv("STUDENT_DATABASE_URL", ""),
    "admin": os.getenv("ADMIN_DATABASE_URL", ""),
}


class BackupRequest(BaseModel):
    database: Literal["student", "admin", "all"]


class RestoreRequest(BaseModel):
    database: Literal["student", "admin"]
    confirm: bool = Field(default=False)


class OutlineUpdate(BaseModel):
    outline: dict[str, Any]


def require_admin(authorization: str | None = Header(None)) -> dict:
    """Reuse the portal admin token until 11_admin_authentication lands."""
    if not authorization:
        raise HTTPException(401, "Sign in to continue.")
    try:
        response = httpx.get(
            f"{AUTH_SERVICE_URL}/me",
            headers={"Authorization": authorization},
            timeout=4,
        )
    except httpx.HTTPError:
        raise HTTPException(503, "Account service unavailable.")
    if response.status_code != 200:
        code = 401 if response.status_code == 401 else 503
        raise HTTPException(code, "Please sign in again.")
    user = response.json()
    if user.get("role") != "ADMIN":
        raise HTTPException(403, "Administrator access required.")
    return user


def connection_env(database: str) -> tuple[dict[str, str], str]:
    url = DATABASES.get(database, "")
    if not url:
        raise HTTPException(503, f"{database} database is not configured.")
    parsed = urlparse(url)
    name = parsed.path.lstrip("/")
    if not name:
        raise HTTPException(503, f"{database} database name is missing.")
    env = dict(os.environ)
    env["PGPASSWORD"] = unquote(parsed.password or "")
    return env, name


def args(database: str) -> list[str]:
    url = DATABASES.get(database, "")
    parsed = urlparse(url)
    return [
        "-h", parsed.hostname or "localhost",
        "-p", str(parsed.port or 5432),
        "-U", unquote(parsed.username or ""),
    ]


def run(command: list[str], env: dict[str, str]) -> None:
    try:
        result = subprocess.run(
            command, env=env, capture_output=True, text=True, timeout=120, check=True
        )
    except subprocess.CalledProcessError as exc:
        detail = (exc.stderr or exc.stdout or "Database command failed.").strip()[-500:]
        raise HTTPException(502, detail)
    except subprocess.TimeoutExpired:
        raise HTTPException(504, "Database command timed out.")


def run_output(command: list[str], env: dict[str, str]) -> bytes:
    """Run a pg tool and return its stdout as raw bytes (SQL may not be UTF-8)."""
    try:
        result = subprocess.run(
            command, env=env, capture_output=True, timeout=120, check=True
        )
    except subprocess.CalledProcessError as exc:
        detail = (exc.stderr or exc.stdout or b"Database command failed.").decode(
            "utf-8", "replace"
        ).strip()[-500:]
        raise HTTPException(502, detail)
    except subprocess.TimeoutExpired:
        raise HTTPException(504, "Database command timed out.")
    return result.stdout


def sql_response(content: bytes, filename: str) -> Response:
    """Send plain SQL straight to the browser as a file attachment."""
    safe = filename.replace('"', "").replace("\r", "").replace("\n", "")
    return Response(
        content=content,
        media_type="application/sql",
        headers={
            "Content-Disposition": f'attachment; filename="{safe}"',
            "Cache-Control": "private, no-store",
        },
    )


def sql_dump(database: str) -> bytes:
    env, name = connection_env(database)
    return run_output(["pg_dump", *args(database), "-Fp", name], env)


def combined_sql() -> bytes:
    """One .sql file carrying both databases when 'all' is selected."""
    chunks: list[bytes] = []
    for database in ("student", "admin"):
        chunks.append(f"-- === {database} database ===\n".encode("utf-8"))
        chunks.append(sql_dump(database))
        chunks.append(b"\n")
    return b"".join(chunks)


def backup_path(name: str) -> Path:
    if not name or "/" in name or "\\" in name or ".." in name or not name.endswith(".dump"):
        raise HTTPException(400, "Invalid backup name.")
    path = BACKUP_DIR / name
    if not path.is_file():
        raise HTTPException(404, "Backup not found.")
    return path


@app.get("/health")
def health():
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    return {
        "status": "ok",
        "service": "admin-management",
        "databases": sorted(DATABASES),
    }


def student_connection():
    url = DATABASES.get("student", "")
    if not url:
        raise HTTPException(503, "Student database is not configured.")
    return connect(url, row_factory=dict_row)


def check_slug(slug: str) -> None:
    if not re.fullmatch(r"[a-z0-9-]{1,120}", slug):
        raise HTTPException(400, "Invalid course slug.")


def count_outline_videos(nodes: list) -> int:
    total = 0
    for node in nodes:
        if not isinstance(node, dict):
            continue
        videos = node.get("videos")
        if isinstance(videos, list):
            total += len(videos)
        children = node.get("children")
        if isinstance(children, list):
            total += count_outline_videos(children)
    return total


@app.get("/courses")
def list_courses(_admin=Depends(require_admin)):
    with student_connection() as conn:
        rows = conn.execute(
            'SELECT slug, data FROM "02_course_table" ORDER BY data->>\'course_id\''
        ).fetchall()
    items = []
    for row in rows:
        data = row["data"]
        outline = data.get("outline") or {}
        items.append({
            "slug": row["slug"],
            "course_id": data.get("course_id", ""),
            "title": data.get("title", row["slug"]),
            "total_videos": outline.get("total_videos", 0),
            "sections": len(outline.get("sections") or []),
        })
    return {"items": items}


@app.get("/courses/{slug}/outline")
def get_course_outline(slug: str, _admin=Depends(require_admin)):
    check_slug(slug)
    with student_connection() as conn:
        row = conn.execute(
            'SELECT data FROM "02_course_table" WHERE slug = %s', (slug,)
        ).fetchone()
    if row is None:
        raise HTTPException(404, "Course not found.")
    outline = row["data"].get("outline") or {"total_videos": 0, "sections": []}
    return {"slug": slug, "outline": outline}


@app.put("/courses/{slug}/outline")
def save_course_outline(
    slug: str, payload: OutlineUpdate, _admin=Depends(require_admin)
):
    check_slug(slug)
    outline = payload.outline
    sections = outline.get("sections")
    if not isinstance(sections, list):
        raise HTTPException(400, "Outline needs a sections list.")
    if len(json.dumps(outline, ensure_ascii=False)) > 4_000_000:
        raise HTTPException(400, "Outline is too large.")
    outline["total_videos"] = count_outline_videos(sections)
    with student_connection() as conn:
        result = conn.execute(
            'UPDATE "02_course_table" '
            "SET data = jsonb_set(data, '{outline}', %s::jsonb, true) "
            "WHERE slug = %s",
            (json.dumps(outline, ensure_ascii=False), slug),
        )
        if result.rowcount == 0:
            raise HTTPException(404, "Course not found.")
    return {"ok": True, "slug": slug, "total_videos": outline["total_videos"]}


@app.get("/backups")
def list_backups(_admin=Depends(require_admin)):
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    items = []
    for path in sorted(BACKUP_DIR.glob("*.dump"), reverse=True):
        stat = path.stat()
        items.append({
            "name": path.name,
            "database": path.name.split("-", 1)[0],
            "size": stat.st_size,
            "modified": datetime.fromtimestamp(stat.st_mtime, timezone.utc).isoformat(),
        })
    return {"items": items}


def _create_one(database: str) -> dict:
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    env, name = connection_env(database)
    target = BACKUP_DIR / (
        f"{database}-{name}-{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}.dump"
    )
    run(["pg_dump", *args(database), "-Fc", "-f", str(target), name], env)
    return {"name": target.name, "database": database, "size": target.stat().st_size}


@app.post("/backups")
def create_backup(payload: BackupRequest, _admin=Depends(require_admin)):
    if payload.database == "all":
        items = [_create_one(database) for database in ("student", "admin")]
        return {"database": "all", "items": items}
    item = _create_one(payload.database)
    # Keep the single-database response shape for existing clients while also
    # exposing `items` so the console can treat every selection the same way.
    return {"database": payload.database, "items": [item], **item}


@app.get("/backups/export")
def export_sql(
    database: Literal["student", "admin", "all"] = Query("all"),
    _admin=Depends(require_admin),
):
    """Generate a fresh plain-SQL export and let the browser save it directly."""
    content = combined_sql() if database == "all" else sql_dump(database)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    return sql_response(content, f"{database}-backup-{stamp}.sql")


@app.get("/backups/{name}/sql")
def download_backup_sql(name: str, _admin=Depends(require_admin)):
    """Convert a stored custom-format dump to a plain .sql download."""
    path = backup_path(name)
    content = run_output(
        ["pg_restore", "-f", "-", "--no-owner", str(path)], dict(os.environ)
    )
    return sql_response(content, f"{path.stem}.sql")


@app.post("/backups/{name}/restore")
def restore_backup(
    name: str, payload: RestoreRequest, _admin=Depends(require_admin)
):
    if not payload.confirm:
        raise HTTPException(400, "Restoring a database requires confirmation.")
    path = backup_path(name)
    env, target = connection_env(payload.database)
    run(
        ["pg_restore", "--clean", "--if-exists", "--no-owner",
         *args(payload.database), "-d", target, str(path)],
        env,
    )
    return {"ok": True, "database": payload.database, "restored_from": name}
