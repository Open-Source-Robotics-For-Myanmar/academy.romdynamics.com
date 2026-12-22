"""Administration API: backup, restore and JSON export for both databases.

The student portal database and the private admin database are backed up as
JSON files (via ``bson.json_util``) in a shared volume. Restores replace the
contents of the selected database and must be confirmed explicitly. Backups
can be downloaded as plain ``.json`` files, including a combined export for
``all``.
"""

from __future__ import annotations

import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal
from uuid import uuid4

import httpx
from bson import json_util
from fastapi import Depends, FastAPI, Header, HTTPException, Query
from fastapi.responses import Response
from pydantic import BaseModel, Field, field_validator
from pymongo import ReturnDocument

from db import get_db, next_id, utcnow
from seed_courses import (
    COURSE_FOLDERS,
    build_documents,
    parse_course_markdown,
    seed_courses,
)

app = FastAPI(title="Admin management API", root_path="/api/admin")

BACKUP_DIR = Path(os.getenv("BACKUP_DIR", "/backups"))
AUTH_SERVICE_URL = os.getenv(
    "AUTH_SERVICE_URL", "http://03_user_authentication:8000"
).rstrip("/")

# Service 12 keeps its historical variable names, but they now hold Mongo URIs.
# Fall back to DATABASE_URL so the shared ``get_db`` helper also works.
DATABASES = {
    "student": os.getenv("STUDENT_DATABASE_URL") or os.getenv("DATABASE_URL", ""),
    "admin": os.getenv("ADMIN_DATABASE_URL", ""),
}
EMAIL_SENDER_URL = os.getenv(
    "EMAIL_SENDER_URL", "http://10_email_sender:8000"
).rstrip("/")
EMAIL_SETTINGS_COLLECTION = "email_settings"
EMAIL_SETTINGS_ID = "smtp"
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


class BackupRequest(BaseModel):
    database: Literal["student", "admin", "all"]


class RestoreRequest(BaseModel):
    database: Literal["student", "admin"]
    confirm: bool = Field(default=False)


class OutlineUpdate(BaseModel):
    outline: dict[str, Any]


class CourseMarkdownCreate(BaseModel):
    course_type: Literal["course", "diploma"]
    markdown: str = Field(min_length=30, max_length=500_000)


class CourseMarkdownUpdate(BaseModel):
    markdown: str = Field(min_length=30, max_length=500_000)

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


# ---------------------------------------------------------------------------
# Mongo access (mirrors the old db_connect_student / connection_env helpers)
# ---------------------------------------------------------------------------

_INDEXES_READY: set[str] = set()


def _ensure_indexes(db) -> None:
    """Create the contract indexes once per database (idempotent)."""
    if db.name in _INDEXES_READY:
        return
    try:
        db["courses"].create_index("slug", unique=True)
        db["users"].create_index("email", unique=True)
        db["admins"].create_index("email", unique=True)
        db["wallets"].create_index("payment_id", unique=True)
        db["course_payments"].create_index(
            "transaction_id",
            unique=True,
            # DRAFT payment documents have transaction_id=None. Only
            # submitted transaction identifiers should enter this index.
            partialFilterExpression={"transaction_id": {"$type": "string"}},
        )
        db["auth_sessions"].create_index([("user_id", 1), ("expires_at", -1)])
        db["login_history"].create_index([("user_id", 1), ("created_at", -1)])
        db["profile_changes"].create_index([("user_id", 1), ("changed_at", -1)])
        db["admin_sessions"].create_index([("admin_id", 1), ("expires_at", -1)])
        db["admin_login_history"].create_index([("admin_id", 1), ("created_at", -1)])
        db["course_payments"].create_index([("user_id", 1), ("created_at", -1)])
        db["course_payments"].create_index([("status", 1), ("submitted_at", -1)])
        db["wallets"].create_index("user_id")
        db["payment_approvals"].create_index("payment_id")
        db["notifications"].create_index([("user_id", 1), ("created_at", -1)])
    except Exception:
        # Index creation is best-effort at request time; the actual operation
        # will surface a real connection problem if the database is down.
        return
    _INDEXES_READY.add(db.name)


def student_db(message: str = "Student database is not configured."):
    """Student portal database."""
    url = DATABASES.get("student", "")
    if url:
        db = get_db(url)
    elif os.getenv("DATABASE_URL"):
        db = get_db()  # shared helper reads DATABASE_URL
    else:
        raise HTTPException(503, message)
    _ensure_indexes(db)
    return db


def managed_db(database: str):
    """Database selected by a backup/restore request.

    Keeps the exact ``"<database> database is not configured."`` 503 message
    that the old ``connection_env`` helper produced.
    """
    if database == "student":
        return student_db("student database is not configured.")
    if not DATABASES.get("admin"):
        raise HTTPException(503, "admin database is not configured.")
    db = get_db(env="ADMIN_DATABASE_URL")
    _ensure_indexes(db)
    return db


# ---------------------------------------------------------------------------
# Backups (Extended JSON dumps of every collection)
# ---------------------------------------------------------------------------


def json_response(content: bytes, filename: str) -> Response:
    """Send a JSON backup straight to the browser as a file attachment."""
    safe = filename.replace('"', "").replace("\r", "").replace("\n", "")
    return Response(
        content=content,
        media_type="application/json",
        headers={
            "Content-Disposition": f'attachment; filename="{safe}"',
            "Cache-Control": "private, no-store",
        },
    )


def dump_data(database: str, db=None) -> dict[str, list]:
    """Return every collection of the selected database as plain Python data."""
    db = db if db is not None else managed_db(database)
    data: dict[str, list] = {}
    for name in db.list_collection_names():
        if name.startswith("system."):
            continue
        data[name] = list(db[name].find())
    return data


def json_dump(database: str, db=None) -> bytes:
    return json_util.dumps(
        dump_data(database, db), ensure_ascii=False, indent=2
    ).encode("utf-8")


def combined_json() -> bytes:
    """One .json file carrying both databases when 'all' is selected."""
    content = {"student": dump_data("student"), "admin": dump_data("admin")}
    return json_util.dumps(content, ensure_ascii=False, indent=2).encode("utf-8")


def backup_path(name: str) -> Path:
    if not name or "/" in name or "\\" in name or ".." in name or not name.endswith(".json"):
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


def _create_one(database: str) -> dict:
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    db = managed_db(database)
    target = BACKUP_DIR / (
        f"{database}-{db.name}-{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}.json"
    )
    target.write_bytes(json_dump(database, db))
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


@app.get("/backups")
def list_backups(_admin=Depends(require_admin)):
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    items = []
    for path in sorted(BACKUP_DIR.glob("*.json"), reverse=True):
        stat = path.stat()
        items.append({
            "name": path.name,
            "database": path.name.split("-", 1)[0],
            "size": stat.st_size,
            "modified": datetime.fromtimestamp(stat.st_mtime, timezone.utc).isoformat(),
        })
    return {"items": items}


@app.get("/backups/export")
def export_backup(
    database: Literal["student", "admin", "all"] = Query("all"),
    _admin=Depends(require_admin),
):
    """Generate a fresh JSON export and let the browser save it directly."""
    content = combined_json() if database == "all" else json_dump(database)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    return json_response(content, f"{database}-backup-{stamp}.json")


@app.get("/backups/{name}/json")
def download_backup_json(name: str, _admin=Depends(require_admin)):
    """Download a stored JSON backup.

    The payload uses Extended JSON with a ``.json`` filename.
    """
    path = backup_path(name)
    return json_response(path.read_bytes(), f"{path.stem}.json")


@app.post("/backups/{name}/restore")
def restore_backup(
    name: str, payload: RestoreRequest, _admin=Depends(require_admin)
):
    if not payload.confirm:
        raise HTTPException(400, "Restoring a database requires confirmation.")
    path = backup_path(name)
    db = managed_db(payload.database)
    try:
        content = json_util.loads(path.read_text(encoding="utf-8"))
    except Exception:
        raise HTTPException(502, "Backup file is not a valid JSON dump.")

    # A combined export nests collections under "student"/"admin"; a regular
    # backup stores a flat collection-name -> documents map.
    collections = content.get(payload.database) if isinstance(content, dict) else None
    if not isinstance(collections, dict):
        collections = content
    if not isinstance(collections, dict):
        raise HTTPException(502, "Backup file is not a valid JSON dump.")

    try:
        for collection_name, docs in collections.items():
            if not isinstance(docs, list):
                continue
            collection = db[collection_name]
            collection.delete_many({})
            if docs:
                collection.insert_many(docs)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(502, f"Restore failed: {exc}"[-500:])
    # Re-create indexes on the freshly restored collections.
    _INDEXES_READY.discard(db.name)
    _ensure_indexes(db)
    return {"ok": True, "database": payload.database, "restored_from": name}


# ---------------------------------------------------------------------------
# Course Markdown source and outline management
# ---------------------------------------------------------------------------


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


COURSE_DATA_DIR = Path(os.getenv("COURSE_DATA_DIR", "/course_data"))
COURSE_TYPE_TO_FOLDER = {kind: folder for folder, kind in COURSE_FOLDERS.items()}


def _course_markdown_path(source_file: str) -> Path:
    parts = Path(source_file).parts
    if len(parts) != 2 or parts[0] not in COURSE_FOLDERS or not parts[1].endswith(".md"):
        raise HTTPException(500, "Course Markdown path is invalid.")
    return COURSE_DATA_DIR / parts[0] / parts[1]


def _write_course_markdown(
    markdown: str,
    folder: str,
    *,
    expected_slug: str | None = None,
) -> dict:
    db = student_db()
    try:
        parsed = parse_course_markdown(markdown, folder, "course.md")
    except (ValueError, TypeError) as exc:
        raise HTTPException(422, str(exc))

    slug = parsed["slug"]
    course_id = parsed["data"]["course_id"]
    existing_by_slug = db["courses"].find_one({"slug": slug})
    existing_by_id = db["courses"].find_one({"data.course_id": course_id})

    if expected_slug is not None:
        if slug != expected_slug:
            raise HTTPException(400, "A course edit cannot change its slug.")
        if existing_by_slug is None:
            raise HTTPException(404, "Course not found.")
        old_data = existing_by_slug.get("data") or {}
        if old_data.get("course_id") != course_id:
            raise HTTPException(400, "A course edit cannot change its course_id.")
        source_file = old_data.get("source_file", "")
        path = _course_markdown_path(source_file)
        folder = path.parent.name
        filename = path.name
    else:
        if existing_by_slug or existing_by_id:
            raise HTTPException(409, "A course with this slug or course_id already exists.")
        filename = f"{course_id}_{slug}.md"
        path = COURSE_DATA_DIR / folder / filename
        if path.exists():
            raise HTTPException(409, "That course Markdown file already exists.")

    # Re-parse with the real filename so the Mongo document stores its source.
    try:
        parsed = parse_course_markdown(markdown, folder, filename)
    except (ValueError, TypeError) as exc:
        raise HTTPException(422, str(exc))

    path.parent.mkdir(parents=True, exist_ok=True)
    previous = path.read_text(encoding="utf-8") if path.is_file() else None
    temporary = path.with_name(f".{path.name}.{uuid4().hex}.tmp")
    temporary.write_text(markdown, encoding="utf-8")
    os.replace(temporary, path)
    try:
        seed_courses(db)
    except Exception as exc:
        if previous is None:
            path.unlink(missing_ok=True)
        else:
            path.write_text(previous, encoding="utf-8")
        raise HTTPException(422, f"Could not seed course Markdown: {exc}")

    return {
        "ok": True,
        "slug": slug,
        "course_id": course_id,
        "source_file": f"{folder}/{filename}",
        "total_videos": parsed["data"]["outline"]["total_videos"],
    }


def _render_outline(nodes: list[dict], level: int = 3) -> list[str]:
    lines: list[str] = []
    for node in nodes:
        if not isinstance(node, dict):
            continue
        heading = "#" * min(6, level) + " " + str(node.get("title", "Section"))
        lines.extend(["", heading, ""])
        videos = node.get("videos")
        if isinstance(videos, list):
            lines.extend(f"{index}. `{video}`" for index, video in enumerate(videos, 1))
            if videos:
                lines.append("")
        children = node.get("children")
        if isinstance(children, list):
            lines.extend(_render_outline(children, level + 1))
    return lines


@app.get("/courses/template")
def course_markdown_template(
    course_type: Literal["course", "diploma"] = Query("course"),
    _admin=Depends(require_admin),
):
    ids = [
        int(document["data"]["course_id"])
        for document in build_documents(COURSE_DATA_DIR)
    ]
    rows = student_db()["courses"].find({}, {"data.course_id": 1})
    for row in rows:
        value = (row.get("data") or {}).get("course_id", "")
        if str(value).isdigit():
            ids.append(int(value))
    next_id = max(ids, default=0) + 1
    course_id = f"{next_id:03d}"
    markdown = f'''---
course_id: "{course_id}"
slug: new-course-{course_id}
title: New course title
category: ""
duration: ""
summary: ""
availability: contact_to_confirm
fees: []
---

### Section 1

#### Subsection

1. `Lesson name`
'''
    return {"course_type": course_type, "markdown": markdown}


@app.post("/courses", status_code=201)
def create_course_markdown(
    payload: CourseMarkdownCreate, _admin=Depends(require_admin)
):
    folder = COURSE_TYPE_TO_FOLDER[payload.course_type]
    return _write_course_markdown(payload.markdown, folder)


@app.get("/courses")
def list_courses(_admin=Depends(require_admin)):
    rows = list(student_db()["courses"].find({}, {"slug": 1, "data": 1}))
    # Sort by course ID ascending, with missing IDs last.
    rows.sort(key=lambda row: (
        (row.get("data") or {}).get("course_id") is None,
        str((row.get("data") or {}).get("course_id") or ""),
    ))
    items = []
    for row in rows:
        data = row.get("data") or {}
        outline = data.get("outline") or {}
        items.append({
            "slug": row.get("slug"),
            "course_id": data.get("course_id", ""),
            "title": data.get("title", row.get("slug")),
            "course_type": data.get("course_type", "course"),
            "total_videos": outline.get("total_videos", 0),
            "sections": len(outline.get("sections") or []),
            "source_file": data.get("source_file", ""),
        })
    return {"items": items}


@app.get("/courses/{slug}/markdown")
def get_course_markdown(slug: str, _admin=Depends(require_admin)):
    check_slug(slug)
    row = student_db()["courses"].find_one({"slug": slug}, {"data.source_file": 1})
    if row is None:
        raise HTTPException(404, "Course not found.")
    source_file = (row.get("data") or {}).get("source_file", "")
    path = _course_markdown_path(source_file)
    if not path.is_file():
        raise HTTPException(404, "Course Markdown file not found.")
    return {"slug": slug, "source_file": source_file,
            "markdown": path.read_text(encoding="utf-8")}


@app.put("/courses/{slug}/markdown")
def update_course_markdown(
    slug: str, payload: CourseMarkdownUpdate, _admin=Depends(require_admin)
):
    check_slug(slug)
    row = student_db()["courses"].find_one({"slug": slug}, {"data": 1})
    if row is None:
        raise HTTPException(404, "Course not found.")
    data = row.get("data") or {}
    source_file = data.get("source_file", "")
    path = _course_markdown_path(source_file)
    return _write_course_markdown(
        payload.markdown,
        path.parent.name,
        expected_slug=slug,
    )


@app.get("/courses/{slug}/outline")
def get_course_outline(slug: str, _admin=Depends(require_admin)):
    check_slug(slug)
    row = student_db()["courses"].find_one({"slug": slug}, {"data.outline": 1})
    if row is None:
        raise HTTPException(404, "Course not found.")
    outline = (row.get("data") or {}).get("outline") or {
        "total_videos": 0, "sections": []
    }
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
    row = student_db()["courses"].find_one({"slug": slug}, {"data": 1})
    if row is None:
        raise HTTPException(404, "Course not found.")
    data = row.get("data") or {}
    source_file = data.get("source_file", "")
    path = _course_markdown_path(source_file)
    if not path.is_file():
        raise HTTPException(404, "Course Markdown file not found.")
    lines = path.read_text(encoding="utf-8").splitlines()
    try:
        front_matter_end = next(
            index for index in range(1, len(lines))
            if lines[index].strip() == "---"
        )
    except StopIteration:
        raise HTTPException(422, "Course Markdown front matter is invalid.")
    markdown = "\n".join(
        lines[:front_matter_end + 1] + [""] +
        _render_outline(sections) + [""]
    )
    result = _write_course_markdown(
        markdown, path.parent.name, expected_slug=slug
    )
    return {"ok": True, "slug": slug, "total_videos": result["total_videos"]}


# ---------------------------------------------------------------------------
# User/payment management for the admin console (student portal database)
# ---------------------------------------------------------------------------


# ---------------------------------------------------------------------------
# Email client / SMTP settings (stored in the private admin database)
# ---------------------------------------------------------------------------


def _email_defaults() -> dict[str, Any]:
    try:
        port = int(os.getenv("EMAIL_SMTP_PORT", "587") or 587)
    except ValueError:
        port = 587
    try:
        timeout = int(os.getenv("EMAIL_TIMEOUT_SECONDS", "15") or 15)
    except ValueError:
        timeout = 15
    security = (os.getenv("EMAIL_SMTP_SECURITY", "starttls") or "starttls").strip().lower()
    if security not in ("starttls", "ssl", "none"):
        security = "starttls"
    return {
        "_id": EMAIL_SETTINGS_ID,
        "host": os.getenv("EMAIL_SMTP_HOST", "").strip(),
        "port": port,
        "security": security,
        "username": os.getenv("EMAIL_SMTP_USERNAME", "academy@romdynamics.com").strip(),
        "password": os.getenv("EMAIL_SMTP_PASSWORD", ""),
        "from_email": os.getenv("EMAIL_FROM_EMAIL", "academy@romdynamics.com").strip(),
        "from_name": os.getenv("EMAIL_FROM_NAME", "ROM Dynamics Academy").strip(),
        "reply_to": os.getenv("EMAIL_REPLY_TO", "").strip(),
        "timeout_seconds": timeout,
        "updated_at": None,
        "updated_by": None,
    }


def email_settings_doc(db) -> dict[str, Any]:
    db[EMAIL_SETTINGS_COLLECTION].update_one(
        {"_id": EMAIL_SETTINGS_ID},
        {"$setOnInsert": _email_defaults()},
        upsert=True,
    )
    return db[EMAIL_SETTINGS_COLLECTION].find_one({"_id": EMAIL_SETTINGS_ID}) or _email_defaults()


def public_email_settings(doc: dict[str, Any]) -> dict[str, Any]:
    configured = bool(
        str(doc.get("host") or "").strip()
        and str(doc.get("username") or "").strip()
        and str(doc.get("password") or "")
        and EMAIL_RE.fullmatch(str(doc.get("from_email") or "").strip())
    )
    return {
        "configured": configured,
        "host": str(doc.get("host") or ""),
        "port": int(doc.get("port") or 587),
        "security": str(doc.get("security") or "starttls"),
        "username": str(doc.get("username") or ""),
        "password_set": bool(doc.get("password")),
        "from_email": str(doc.get("from_email") or ""),
        "from_name": str(doc.get("from_name") or ""),
        "reply_to": str(doc.get("reply_to") or ""),
        "timeout_seconds": int(doc.get("timeout_seconds") or 15),
        "updated_at": (
            doc["updated_at"].isoformat() if doc.get("updated_at") else None
        ),
        "updated_by": doc.get("updated_by"),
    }


class EmailSettingsRequest(BaseModel):
    host: str = Field(min_length=1, max_length=255)
    port: int = Field(ge=1, le=65535)
    security: Literal["starttls", "ssl", "none"] = "starttls"
    username: str = Field(min_length=1, max_length=254)
    password: str | None = Field(default=None, max_length=1024)
    from_email: str = Field(min_length=3, max_length=254)
    from_name: str = Field(default="", max_length=200)
    reply_to: str = Field(default="", max_length=254)
    timeout_seconds: int = Field(default=15, ge=3, le=120)

    @field_validator("host")
    @classmethod
    def valid_host(cls, value: str) -> str:
        value = value.strip()
        if not value or any(char.isspace() or char in "/\\@" for char in value):
            raise ValueError("Enter a valid SMTP hostname.")
        return value

    @field_validator("username")
    @classmethod
    def valid_username(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("SMTP username is required.")
        return value

    @field_validator("from_email")
    @classmethod
    def valid_from_email(cls, value: str) -> str:
        value = value.strip().lower()
        if not EMAIL_RE.fullmatch(value):
            raise ValueError("Enter a valid sender email address.")
        return value

    @field_validator("from_name", "reply_to")
    @classmethod
    def strip_text(cls, value: str) -> str:
        return value.strip()

    @field_validator("reply_to")
    @classmethod
    def valid_reply_to(cls, value: str) -> str:
        if value and not EMAIL_RE.fullmatch(value):
            raise ValueError("Enter a valid reply-to email address.")
        return value


class EmailTestRequest(BaseModel):
    to: str = Field(min_length=3, max_length=254)
    subject: str = Field(
        default="ROM Dynamics Academy email test", min_length=1, max_length=200
    )
    message: str = Field(
        default="This is a test email from the ROM Dynamics Academy admin console.",
        max_length=10_000,
    )

    @field_validator("to")
    @classmethod
    def valid_to(cls, value: str) -> str:
        value = value.strip().lower()
        if not EMAIL_RE.fullmatch(value):
            raise ValueError("Enter a valid recipient email address.")
        return value


class EmailSendRequest(EmailTestRequest):
    subject: str = Field(min_length=1, max_length=200)
    message: str = Field(min_length=1, max_length=10_000)


def _deliver_email(to: str, subject: str, message: str) -> dict[str, Any]:
    try:
        response = httpx.post(
            f"{EMAIL_SENDER_URL}/send",
            json={"to": [to], "subject": subject, "text": message},
            timeout=30,
        )
    except httpx.HTTPError:
        raise HTTPException(502, "Email sender service is unavailable.")
    if response.status_code >= 400:
        detail = "Email could not be sent. Check the SMTP settings."
        try:
            body = response.json()
            if isinstance(body, dict) and body.get("detail"):
                detail = str(body["detail"])
        except ValueError:
            pass
        raise HTTPException(502, detail)
    try:
        return response.json()
    except ValueError:
        return {"ok": True}


@app.get("/email/settings")
def get_email_settings(_admin=Depends(require_admin)):
    return public_email_settings(email_settings_doc(managed_db("admin")))


@app.put("/email/settings")
def save_email_settings(
    payload: EmailSettingsRequest, admin=Depends(require_admin)
):
    db = managed_db("admin")
    existing = email_settings_doc(db)
    password = payload.password
    if not password:
        password = str(existing.get("password") or "")
    if not password:
        raise HTTPException(422, "SMTP password is required.")
    updated = {
        "host": payload.host,
        "port": payload.port,
        "security": payload.security,
        "username": payload.username,
        "password": password,
        "from_email": payload.from_email,
        "from_name": payload.from_name,
        "reply_to": payload.reply_to,
        "timeout_seconds": payload.timeout_seconds,
        "updated_at": utcnow(),
        "updated_by": int(admin["id"]),
    }
    db[EMAIL_SETTINGS_COLLECTION].update_one(
        {"_id": EMAIL_SETTINGS_ID}, {"$set": updated}, upsert=True
    )
    doc = db[EMAIL_SETTINGS_COLLECTION].find_one({"_id": EMAIL_SETTINGS_ID})
    return public_email_settings(doc or updated)


@app.post("/email/test")
def send_test_email(payload: EmailTestRequest, _admin=Depends(require_admin)):
    return _deliver_email(payload.to, payload.subject, payload.message)


@app.post("/email/send")
def send_email(payload: EmailSendRequest, _admin=Depends(require_admin)):
    return _deliver_email(payload.to, payload.subject, payload.message)


@app.get("/summary")
def summary(_admin=Depends(require_admin)):
    db = student_db()
    now = utcnow()
    return {
        "users": db["users"].count_documents({}),
        "activeUsers": db["users"].count_documents({"is_active": True}),
        "lockedUsers": db["users"].count_documents({"is_active": False}),
        "pendingPayments": db["course_payments"].count_documents({"status": "PENDING"}),
        "approvedPayments": db["course_payments"].count_documents({"status": "APPROVED"}),
        "activeSessions": db["auth_sessions"].count_documents({
            "revoked_at": None, "expires_at": {"$gt": now},
        }),
    }


@app.get("/users")
def users(q: str = "", status: str = "all", _admin=Depends(require_admin)):
    db = student_db()
    filters: dict[str, Any] = {}
    if q:
        pattern = re.compile(re.escape(q.lower()), re.IGNORECASE)
        filters["$or"] = [{"email": pattern}, {"full_name": pattern}]
    if status == "locked":
        filters["is_active"] = False
    elif status == "active":
        filters["is_active"] = True
    elif status == "pending":
        filters["email_verified_at"] = None

    rows = list(db["users"].find(filters).sort("id", -1).limit(200))
    now = utcnow()
    user_ids = [row.get("id") for row in rows]
    last_sessions: dict[Any, Any] = {}
    for session in db["auth_sessions"].find(
        {
            "user_id": {"$in": user_ids},
            "revoked_at": None,
            "expires_at": {"$gt": now},
        },
        {"user_id": 1, "expires_at": 1},
    ).sort("expires_at", -1):
        last_sessions.setdefault(session.get("user_id"), session.get("expires_at"))

    return {
        "items": [
            {
                "id": row.get("id"),
                "fullName": row.get("full_name"),
                "email": row.get("email"),
                "role": row.get("role"),
                "locked": not row.get("is_active"),
                "approved": row.get("email_verified_at") is not None,
                "icon": row.get("icon"),
                "lastSignIn": (last_sessions[row["id"]].isoformat()
                               if row.get("id") in last_sessions
                               and last_sessions[row["id"]] is not None else None),
                "createdAt": row["created_at"].isoformat() if row.get("created_at") else None,
            }
            for row in rows
        ]
    }


class LockRequest(BaseModel):
    locked: bool


class ApproveRequest(BaseModel):
    approved: bool


def audit_user_change(db, user_id: int, field: str, old, new) -> None:
    db["profile_changes"].insert_one({
        "id": next_id(db, "profile_changes"),
        "user_id": user_id,
        "field": field,
        "old_value": str(old).lower() if old is not None else None,
        "new_value": str(new).lower() if new is not None else None,
        "changed_by": "ADMIN",
        "changed_at": utcnow(),
    })


@app.post("/users/{user_id}/lock")
def set_locked(user_id: int, payload: LockRequest, _admin=Depends(require_admin)):
    db = student_db()
    users = db["users"]
    row = users.find_one({"id": user_id}, {"id": 1, "is_active": 1})
    if not row:
        raise HTTPException(404, "User not found.")
    active = not payload.locked
    if active != row.get("is_active"):
        users.update_one(
            {"id": user_id},
            {"$set": {"is_active": active, "updated_at": utcnow()}},
        )
        audit_user_change(db, user_id, "is_active", row.get("is_active"), active)
        if payload.locked:
            db["auth_sessions"].update_many(
                {"user_id": user_id, "revoked_at": None},
                {"$set": {"revoked_at": utcnow()}},
            )
    return {"ok": True, "locked": payload.locked}


@app.post("/users/{user_id}/approve")
def set_approved(user_id: int, payload: ApproveRequest, _admin=Depends(require_admin)):
    db = student_db()
    users = db["users"]
    row = users.find_one({"id": user_id}, {"id": 1, "email_verified_at": 1})
    if not row:
        raise HTTPException(404, "User not found.")
    verified = None if not payload.approved else (
        row.get("email_verified_at") or utcnow()
    )
    if verified != row.get("email_verified_at"):
        users.update_one(
            {"id": user_id},
            {"$set": {"email_verified_at": verified, "updated_at": utcnow()}},
        )
        audit_user_change(
            db, user_id, "email_verified_at", row.get("email_verified_at"), verified
        )
    return {"ok": True, "approved": payload.approved}


@app.get("/payments")
def payments(_admin=Depends(require_admin)):
    db = student_db()
    rows = list(
        db["course_payments"].find(
            {"status": {"$ne": "DRAFT"}},
            {
                "id": 1, "user_id": 1, "amount_mmk": 1, "status": 1,
                "submitted_at": 1, "course_title": 1,
            },
        ).sort("submitted_at", -1).limit(200)
    )
    emails = {
        user["id"]: user.get("email")
        for user in db["users"].find(
            {"id": {"$in": [row.get("user_id") for row in rows]}},
            {"id": 1, "email": 1},
        )
    }
    return {
        "items": [
            {
                "id": str(row.get("id")),
                "user": emails.get(row.get("user_id")),
                "amount": row.get("amount_mmk"),
                "status": row.get("status"),
                "submittedAt": row["submitted_at"].isoformat() if row.get("submitted_at") else None,
                "course": row.get("course_title"),
            }
            for row in rows
        ]
    }


class ReviewRequest(BaseModel):
    decision: Literal["APPROVED", "REJECTED"]


def ensure_payment_approval(db, payment_id: str, decision: str, admin: dict) -> None:
    db["payment_approvals"].update_one(
        {"payment_id": payment_id},
        {"$setOnInsert": {
            "payment_id": payment_id,
            "admin_id": int(admin["id"]),
            "telegram_user_id": None,
            "decision": decision,
            "reviewed_at": utcnow(),
        }},
        upsert=True,
    )


def ensure_payment_credit(db, payment: dict) -> None:
    payment_id = str(payment.get("id") or payment.get("_id"))
    db["wallets"].update_one(
        {"payment_id": payment_id},
        {"$setOnInsert": {
            "payment_id": payment_id,
            "user_id": payment.get("user_id"),
            "pcd": float(payment.get("pcd") or 0),
            "created_at": utcnow(),
        }},
        upsert=True,
    )


def ensure_payment_notification(db, payment: dict, decision: str) -> None:
    payment_id = str(payment.get("id") or payment.get("_id"))
    approved = decision == "APPROVED"
    db["notifications"].update_one(
        {"_id": f"payment:{payment_id}"},
        {"$setOnInsert": {
            "user_id": payment.get("user_id"),
            "type": "PAYMENT_APPROVED" if approved else "PAYMENT_REJECTED",
            "title": "Payment approved" if approved else "Payment not approved",
            "message": (
                f"Your payment for {payment.get('course_title', 'your course')} "
                + ("was approved. It is now in My Learning."
                   if approved else "was not approved. Please contact the academy.")
            ),
            "payment_id": payment_id,
            "course_slug": payment.get("course_slug"),
            "created_at": utcnow(),
            "read_at": None,
        }},
        upsert=True,
    )


@app.post("/payments/{payment_id}/review")
def review_payment(payment_id: str, payload: ReviewRequest,
                   admin=Depends(require_admin)):
    """Review a payment and idempotently ensure its credit and notification."""
    reviewer = int(admin["id"])
    try:
        db = student_db()
        payments = db["course_payments"]
        row = payments.find_one(
            {"$or": [{"id": payment_id}, {"_id": payment_id}]}
        )
        if not row or row.get("status") == "DRAFT":
            raise HTTPException(404, "Payment not found.")
        if row.get("status") != "PENDING":
            if row.get("status") == payload.decision:
                # Repair credit/notification if a previous request completed
                # the status change but failed before its remaining writes.
                ensure_payment_approval(db, payment_id, payload.decision, admin)
                if payload.decision == "APPROVED":
                    ensure_payment_credit(db, row)
                ensure_payment_notification(db, row, payload.decision)
                return {"ok": True, "decision": payload.decision}
            raise HTTPException(409, "Already reviewed.")

        updated = payments.find_one_and_update(
            {"_id": row["_id"], "status": "PENDING"},
            {"$set": {"status": payload.decision}},
            return_document=ReturnDocument.AFTER,
        )
        if updated is None:
            current = payments.find_one({"_id": row["_id"]})
            if not current or current.get("status") != payload.decision:
                raise HTTPException(409, "Already reviewed.")
            updated = current

        ensure_payment_approval(db, payment_id, payload.decision, admin)
        if payload.decision == "APPROVED":
            ensure_payment_credit(db, updated)
        ensure_payment_notification(db, updated, payload.decision)
    except HTTPException:
        raise
    except Exception:
        raise HTTPException(502, "Payment review failed.")
    try:
        with httpx.Client(timeout=4) as client:
            client.post(
                f"{os.getenv('TELEGRAM_SERVICE_URL', 'http://08_telegram_bot_monitoring_api_logs:8000')}/notify",
                json={"event": "PAYMENT_" + payload.decision,
                      "user": {"email": admin.get("email", "")},
                      "message": f"Payment {payment_id} · {payload.decision} by admin #{reviewer}"},
            )
    except httpx.HTTPError:
        pass
    return {"ok": True, "decision": payload.decision}


@app.get("/users/{user_id}")
def user_detail(user_id: int, _admin=Depends(require_admin)):
    db = student_db()
    user = db["users"].find_one({"id": user_id})
    if not user:
        raise HTTPException(404, "User not found.")
    payments = list(
        db["course_payments"].find(
            {"user_id": user_id, "status": {"$ne": "DRAFT"}}
        ).sort("created_at", -1)
    )
    wallet_rows = list(db["wallets"].aggregate([
        {"$match": {"user_id": user_id}},
        {"$group": {
            "_id": None,
            "balance": {"$sum": "$pcd"},
            "credits": {"$sum": 1},
        }},
    ]))
    wallet = wallet_rows[0] if wallet_rows else {"balance": 0, "credits": 0}
    logins = list(
        db["login_history"].find({"user_id": user_id}).sort("created_at", -1).limit(25)
    )
    changes = list(
        db["profile_changes"].find({"user_id": user_id}).sort("changed_at", -1).limit(25)
    )
    active_sessions = db["auth_sessions"].count_documents({
        "user_id": user_id, "revoked_at": None, "expires_at": {"$gt": utcnow()},
    })

    def iso(value):
        return value.isoformat() if value is not None else None

    return {
        "id": user.get("id"),
        "fullName": user.get("full_name"),
        "email": user.get("email"),
        "role": user.get("role"),
        "locked": not user.get("is_active"),
        "approved": user.get("email_verified_at") is not None,
        "phoneNumber": user.get("phone_number"),
        "country": user.get("country"),
        "educationOrCareer": user.get("education_or_career"),
        "icon": user.get("icon"),
        "createdAt": iso(user.get("created_at")),
        "activeSessions": active_sessions,
        "wallet": {
            "balance": float(wallet.get("balance") or 0),
            "credits": wallet.get("credits", 0),
        },
        "courses": [
            {
                "paymentId": str(row.get("id")),
                "slug": row.get("course_slug"),
                "title": row.get("course_title"),
                "amountMmk": row.get("amount_mmk"),
                "pcd": float(row.get("pcd") or 0),
                "status": row.get("status"),
                "transactionId": row.get("transaction_id"),
                "submittedAt": iso(row.get("submitted_at")),
                "createdAt": iso(row.get("created_at")),
            }
            for row in payments
        ],
        "logins": [
            {
                "event": row.get("event"),
                "success": row.get("success"),
                "reason": row.get("failure_reason"),
                "ip": row.get("ip_address"),
                "at": iso(row.get("created_at")),
            }
            for row in logins
        ],
        "changes": [
            {
                "field": row.get("field"),
                "oldValue": row.get("old_value"),
                "newValue": row.get("new_value"),
                "changedBy": row.get("changed_by"),
                "at": iso(row.get("changed_at")),
            }
            for row in changes
        ],
    }
