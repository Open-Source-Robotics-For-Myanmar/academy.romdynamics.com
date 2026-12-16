"""Administration API: backup and restore for both PostgreSQL databases.

The student portal database and the private admin database are backed up as
custom-format pg_dump files in a shared volume. Restores replace the contents
of the selected database and must be confirmed explicitly.
"""

from __future__ import annotations

import os
import subprocess
from datetime import datetime, timezone
from pathlib import Path
from typing import Literal
from urllib.parse import unquote, urlparse

import httpx
from fastapi import Depends, FastAPI, Header, HTTPException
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
    database: Literal["student", "admin"]


class RestoreRequest(BaseModel):
    database: Literal["student", "admin"]
    confirm: bool = Field(default=False)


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


@app.post("/backups")
def create_backup(payload: BackupRequest, _admin=Depends(require_admin)):
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    env, name = connection_env(payload.database)
    target = BACKUP_DIR / (
        f"{payload.database}-{name}-{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}.dump"
    )
    run(["pg_dump", *args(payload.database), "-Fc", "-f", str(target), name], env)
    return {"name": target.name, "database": payload.database, "size": target.stat().st_size}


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
