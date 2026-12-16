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


def db_connect_student():
    from psycopg import connect
    from psycopg.rows import dict_row
    return connect(DATABASES["student"], row_factory=dict_row)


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


# ---------------------------------------------------------------------------
# User/payment management for the admin console (student portal database)
# ---------------------------------------------------------------------------

STUDENT_USERS = '"01_user_authentication_table"'
STUDENT_PAYMENTS = '"04_courses_payment_table"'
STUDENT_SESSIONS = '"22_auth_sessions"'
PROFILE_CHANGES = '"24_user_profile_change_table"'


@app.get("/summary")
def summary(_admin=Depends(require_admin)):
    with db_connect_student() as conn:
        counts = conn.execute(f"""
            SELECT
              (SELECT count(*) FROM {STUDENT_USERS}) AS users,
              (SELECT count(*) FROM {STUDENT_USERS} WHERE is_active) AS active,
              (SELECT count(*) FROM {STUDENT_USERS} WHERE NOT is_active) AS locked,
              (SELECT count(*) FROM {STUDENT_SESSIONS}
                WHERE revoked_at IS NULL AND expires_at > now()) AS sessions,
              (SELECT count(*) FROM {STUDENT_PAYMENTS} WHERE status='PENDING') AS pending,
              (SELECT count(*) FROM {STUDENT_PAYMENTS} WHERE status='APPROVED') AS approved
        """).fetchone()
    return {
        "users": counts["users"],
        "activeUsers": counts["active"],
        "lockedUsers": counts["locked"],
        "pendingPayments": counts["pending"],
        "approvedPayments": counts["approved"],
        "activeSessions": counts["sessions"],
    }


@app.get("/users")
def users(q: str = "", status: str = "all", _admin=Depends(require_admin)):
    where = []
    params: list[object] = []
    if q:
        where.append("(lower(u.email) LIKE %s OR lower(u.full_name) LIKE %s)")
        params += [f"%{q.lower()}%", f"%{q.lower()}%"]
    if status == "locked":
        where.append("NOT u.is_active")
    elif status == "active":
        where.append("u.is_active")
    elif status == "pending":
        where.append("u.email_verified_at IS NULL")
    clause = f"WHERE {' AND '.join(where)}" if where else ""
    with db_connect_student() as conn:
        rows = conn.execute(f"""
            SELECT u.id,u.full_name,u.email,u.role,u.is_active,u.email_verified_at,
                   u.icon,u.created_at,
                   (SELECT max(s.expires_at) FROM {STUDENT_SESSIONS} s
                     WHERE s.user_id=u.id AND s.revoked_at IS NULL AND s.expires_at>now())
                   AS last_session
            FROM {STUDENT_USERS} u {clause}
            ORDER BY u.id DESC LIMIT 200
        """, tuple(params)).fetchall()
    return {
        "items": [
            {
                "id": row["id"],
                "fullName": row["full_name"],
                "email": row["email"],
                "role": row["role"],
                "locked": not row["is_active"],
                "approved": row["email_verified_at"] is not None,
                "icon": row.get("icon"),
                "lastSignIn": row["last_session"].isoformat() if row["last_session"] else None,
                "createdAt": row["created_at"].isoformat() if row["created_at"] else None,
            }
            for row in rows
        ]
    }


class LockRequest(BaseModel):
    locked: bool


class ApproveRequest(BaseModel):
    approved: bool


def audit_user_change(conn, user_id: int, field: str, old, new) -> None:
    conn.execute(
        f"""INSERT INTO {PROFILE_CHANGES}
            (user_id,field,old_value,new_value,changed_by) VALUES (%s,%s,%s,%s,'ADMIN')""",
        (user_id, field, str(old).lower() if old is not None else None,
         str(new).lower() if new is not None else None),
    )


@app.post("/users/{user_id}/lock")
def set_locked(user_id: int, payload: LockRequest, _admin=Depends(require_admin)):
    with db_connect_student() as conn:
        row = conn.execute(
            f"SELECT id,is_active FROM {STUDENT_USERS} WHERE id=%s", (user_id,)
        ).fetchone()
        if not row:
            raise HTTPException(404, "User not found.")
        active = not payload.locked
        if active != row["is_active"]:
            conn.execute(
                f"UPDATE {STUDENT_USERS} SET is_active=%s,updated_at=now() WHERE id=%s",
                (active, user_id),
            )
            audit_user_change(conn, user_id, "is_active", row["is_active"], active)
            if payload.locked:
                conn.execute(
                    'UPDATE "22_auth_sessions" SET revoked_at=now() '
                    'WHERE user_id=%s AND revoked_at IS NULL', (user_id,)
                )
            conn.commit()
    return {"ok": True, "locked": payload.locked}


@app.post("/users/{user_id}/approve")
def set_approved(user_id: int, payload: ApproveRequest, _admin=Depends(require_admin)):
    with db_connect_student() as conn:
        row = conn.execute(
            f"SELECT id,email_verified_at FROM {STUDENT_USERS} WHERE id=%s", (user_id,)
        ).fetchone()
        if not row:
            raise HTTPException(404, "User not found.")
        verified = None if not payload.approved else (row["email_verified_at"] or datetime.now(timezone.utc))
        if verified != row["email_verified_at"]:
            conn.execute(
                f"UPDATE {STUDENT_USERS} SET email_verified_at=%s,updated_at=now() WHERE id=%s",
                (verified, user_id),
            )
            audit_user_change(conn, user_id, "email_verified_at",
                              row["email_verified_at"], verified)
            conn.commit()
    return {"ok": True, "approved": payload.approved}


@app.get("/payments")
def payments(_admin=Depends(require_admin)):
    with db_connect_student() as conn:
        rows = conn.execute(f"""
            SELECT p.id,u.email,p.amount_mmk,p.status,p.submitted_at,p.course_title
            FROM {STUDENT_PAYMENTS} p
            JOIN {STUDENT_USERS} u ON u.id=p.user_id
            WHERE p.status<>'DRAFT'
            ORDER BY p.submitted_at DESC NULLS LAST LIMIT 200
        """).fetchall()
    return {
        "items": [
            {
                "id": str(row["id"]),
                "user": row["email"],
                "amount": row["amount_mmk"],
                "status": row["status"],
                "submittedAt": row["submitted_at"].isoformat() if row["submitted_at"] else None,
                "course": row["course_title"],
            }
            for row in rows
        ]
    }


class ReviewRequest(BaseModel):
    decision: Literal["APPROVED", "REJECTED"]


@app.post("/payments/{payment_id}/review")
def review_payment(payment_id: str, payload: ReviewRequest,
                   admin=Depends(require_admin)):
    """Decide a payment in the student database.

    05_students_wallet's web endpoint ties the reviewer to a student-table
    user ID, which collides with the separate admin account IDs. The dedicated
    admin console records its reviewer in telegram_user_id instead (no FK),
    so any administrator can review any payment.
    """
    reviewer = int(admin["id"])
    try:
        with db_connect_student() as conn:
            row = conn.execute(
                f"""SELECT id,user_id,status,pcd FROM {STUDENT_PAYMENTS}
                    WHERE id=%s FOR UPDATE""", (payment_id,)
            ).fetchone()
            if not row or row["status"] == "DRAFT":
                raise HTTPException(404, "Payment not found.")
            if row["status"] != "PENDING":
                if row["status"] == payload.decision:
                    return {"ok": True}
                raise HTTPException(409, "Already reviewed.")
            conn.execute(
                """INSERT INTO "05_admin_payment_approval_table"
                   (payment_id,admin_id,telegram_user_id,decision)
                   VALUES (%s,NULL,%s,%s)""",
                (payment_id, reviewer, payload.decision),
            )
            conn.execute(
                f"UPDATE {STUDENT_PAYMENTS} SET status=%s WHERE id=%s",
                (payload.decision, payment_id),
            )
            if payload.decision == "APPROVED":
                conn.execute(
                    """INSERT INTO "06_student_wallet_table"(payment_id,user_id,pcd)
                       VALUES (%s,%s,%s) ON CONFLICT DO NOTHING""",
                    (payment_id, row["user_id"], row["pcd"]),
                )
            conn.commit()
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
    with db_connect_student() as conn:
        user = conn.execute(f"""
            SELECT id,full_name,email,role,is_active,email_verified_at,
                   phone_number,country,education_or_career,icon,
                   created_at,updated_at
            FROM {STUDENT_USERS} WHERE id=%s
        """, (user_id,)).fetchone()
        if not user:
            raise HTTPException(404, "User not found.")
        payments = conn.execute(f"""
            SELECT id,course_slug,course_title,amount_mmk,pcd,status,
                   transaction_id,submitted_at,created_at
            FROM {STUDENT_PAYMENTS} WHERE user_id=%s AND status<>'DRAFT'
            ORDER BY created_at DESC
        """, (user_id,)).fetchall()
        wallet = conn.execute(
            'SELECT COALESCE(sum(pcd),0) AS balance, count(*) AS credits '
            'FROM "06_student_wallet_table" WHERE user_id=%s', (user_id,)
        ).fetchone()
        logins = conn.execute(f"""
            SELECT event,success,failure_reason,ip_address,created_at
            FROM "21_user_login_history_table" WHERE user_id=%s
            ORDER BY created_at DESC LIMIT 25
        """, (user_id,)).fetchall()
        changes = conn.execute(f"""
            SELECT field,old_value,new_value,changed_by,changed_at
            FROM {PROFILE_CHANGES} WHERE user_id=%s
            ORDER BY changed_at DESC LIMIT 25
        """, (user_id,)).fetchall()
        sessions = conn.execute(f"""
            SELECT count(*) AS n FROM {STUDENT_SESSIONS}
            WHERE user_id=%s AND revoked_at IS NULL AND expires_at>now()
        """, (user_id,)).fetchone()

    def iso(value):
        return value.isoformat() if value is not None else None

    return {
        "id": user["id"],
        "fullName": user["full_name"],
        "email": user["email"],
        "role": user["role"],
        "locked": not user["is_active"],
        "approved": user["email_verified_at"] is not None,
        "phoneNumber": user["phone_number"],
        "country": user["country"],
        "educationOrCareer": user["education_or_career"],
        "icon": user["icon"],
        "createdAt": iso(user["created_at"]),
        "activeSessions": sessions["n"],
        "wallet": {
            "balance": float(wallet["balance"]),
            "credits": wallet["credits"],
        },
        "courses": [
            {
                "paymentId": str(row["id"]),
                "slug": row["course_slug"],
                "title": row["course_title"],
                "amountMmk": row["amount_mmk"],
                "pcd": float(row["pcd"]),
                "status": row["status"],
                "transactionId": row["transaction_id"],
                "submittedAt": iso(row["submitted_at"]),
                "createdAt": iso(row["created_at"]),
            }
            for row in payments
        ],
        "logins": [
            {
                "event": row["event"],
                "success": row["success"],
                "reason": row["failure_reason"],
                "ip": row["ip_address"],
                "at": iso(row["created_at"]),
            }
            for row in logins
        ],
        "changes": [
            {
                "field": row["field"],
                "oldValue": row["old_value"],
                "newValue": row["new_value"],
                "changedBy": row["changed_by"],
                "at": iso(row["changed_at"]),
            }
            for row in changes
        ],
    }
