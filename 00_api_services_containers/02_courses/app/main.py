"""ROM Dynamics Learn — application service.

This service owns the authenticated academy workflow: sign in, catalogue,
checkout, payment success, admin approval, wallet crediting and per-module
learning progress. It shares the PostgreSQL schema from
``database_design/postgresql_database_design_v1`` with the rest of the stack.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import math
import os
import secrets
import uuid
from contextlib import asynccontextmanager, contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Iterator

import psycopg
from fastapi import Body, Depends, FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from psycopg.rows import dict_row


DATABASE_URL = os.getenv(
    "DATABASE_URL",
    "postgresql://learn:learn@localhost:5432/learn",
)
AUTH_SECRET = os.getenv("AUTH_SECRET", "dev-only-secret-change-me")
SCHEMA_DIR = Path(os.getenv("SCHEMA_DIR", "/database_design/postgresql_database_design_v1"))
ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "admin@romdynamics.test")
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "admin12345")
TOKEN_TTL_HOURS = int(os.getenv("TOKEN_TTL_HOURS", "24"))
POINTS_PER_100K_MMK = 1


# ---------------------------------------------------------------------------
# Database helpers
# ---------------------------------------------------------------------------


@contextmanager
def db() -> Iterator[psycopg.Connection]:
    with psycopg.connect(DATABASE_URL, row_factory=dict_row) as connection:
        yield connection


def init_db() -> None:
    """Create the schema on first boot, then seed catalogue/admin rows."""
    with db() as connection:
        exists = connection.execute("SELECT to_regclass('public.users') AS exists").fetchone()
        if exists is None or exists["exists"] is None:
            table_sql = (SCHEMA_DIR / "table.sql").read_text(encoding="utf-8")
            index_sql = (SCHEMA_DIR / "Index.sql").read_text(encoding="utf-8")
            connection.execute(table_sql)
            connection.execute(index_sql)

    seed()


def seed() -> None:
    with db() as connection:
        course_count = connection.execute("SELECT COUNT(*) AS n FROM courses").fetchone()["n"]
        if course_count == 0:
            catalogue = [
                (
                    "Robotics Engineering Foundations",
                    "Sensors, actuators, control loops and the practical maths behind real robots.",
                    250000,
                    [
                        ("Orientation: how a robot moves", 1),
                        ("Sensors and actuator basics", 2),
                        ("Control loops in practice", 3),
                    ],
                ),
                (
                    "Modern Robot Learning from Scratch",
                    "Build perception and control skills from first principles with small experiments.",
                    100000,
                    [
                        ("What machine learning can and cannot do", 1),
                        ("Perception for a moving robot", 2),
                        ("Closing the loop: control and learning", 3),
                        ("Capstone: a simple autonomous task", 4),
                    ],
                ),
                (
                    "Computer Vision for Autonomous Systems",
                    "Cameras, calibration, detection and the pipelines that feed autonomous decisions.",
                    300000,
                    [
                        ("Images, cameras and calibration", 1),
                        ("Detection and tracking fundamentals", 2),
                    ],
                ),
                (
                    "Mechatronics Integration Lab",
                    "Combine mechanical, electrical and software parts into one working system.",
                    150000,
                    [
                        ("System integration thinking", 1),
                        ("Power, motion and firmware boundaries", 2),
                    ],
                ),
            ]

            for title, description, amount_mmk, modules in catalogue:
                course_id = connection.execute(
                    """
                    INSERT INTO courses (course_name, description, course_amount, is_active)
                    VALUES (%s, %s, %s, true)
                    RETURNING course_id
                    """,
                    (title, description, amount_mmk),
                ).fetchone()["course_id"]

                for module_name, order in modules:
                    connection.execute(
                        """
                        INSERT INTO course_modules (course_id, module_name, module_order, is_active)
                        VALUES (%s, %s, %s, true)
                        """,
                        (course_id, module_name, order),
                    )

        admin = connection.execute(
            "SELECT user_id FROM users WHERE email = %s",
            (ADMIN_EMAIL.lower(),),
        ).fetchone()
        if admin is None:
            user_id = connection.execute(
                """
                INSERT INTO users (full_name, email, phone_number, user_role, is_active)
                VALUES (%s, %s, %s, 'ADMIN', true)
                RETURNING user_id
                """,
                ("ROM Dynamics Admin", ADMIN_EMAIL.lower(), None),
            ).fetchone()["user_id"]
            connection.execute(
                """
                INSERT INTO user_authentication (user_id, password_hash, is_locked)
                VALUES (%s, %s, false)
                """,
                (user_id, hash_password(ADMIN_PASSWORD)),
            )
            connection.execute(
                "INSERT INTO wallets (user_id, point_balance) VALUES (%s, 0)",
                (user_id,),
            )


# ---------------------------------------------------------------------------
# Auth (password hashing + signed bearer tokens, no extra dependency)
# ---------------------------------------------------------------------------


def b64url(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def create_token(user: dict[str, Any]) -> str:
    now = datetime.now(timezone.utc)
    header = {"alg": "HS256", "typ": "JWT"}
    payload = {
        "sub": str(user["user_id"]),
        "role": user["user_role"],
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(hours=TOKEN_TTL_HOURS)).timestamp()),
    }
    encoded_header = b64url(json.dumps(header, separators=(",", ":")).encode())
    encoded_payload = b64url(json.dumps(payload, separators=(",", ":")).encode())
    signature = hmac.new(
        AUTH_SECRET.encode(),
        f"{encoded_header}.{encoded_payload}".encode(),
        hashlib.sha256,
    ).digest()
    return f"{encoded_header}.{encoded_payload}.{b64url(signature)}"


def decode_token(token: str) -> dict[str, Any]:
    try:
        encoded_header, encoded_payload, encoded_signature = token.split(".")
        expected = hmac.new(
            AUTH_SECRET.encode(),
            f"{encoded_header}.{encoded_payload}".encode(),
            hashlib.sha256,
        ).digest()
        if not hmac.compare_digest(expected, b64url_bytes(encoded_signature)):
            raise ValueError("bad signature")
        payload = json.loads(base64.urlsafe_b64decode(encoded_payload + "=="))
        if int(payload["exp"]) < int(datetime.now(timezone.utc).timestamp()):
            raise ValueError("expired")
        return payload
    except Exception as exc:  # noqa: BLE001 - any malformed token is unauthenticated
        raise ValueError("invalid token") from exc


def b64url_bytes(value: str) -> bytes:
    return base64.urlsafe_b64decode(value + "=" * (-len(value) % 4))


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    derived = hashlib.scrypt(
        password.encode(),
        salt=salt,
        n=2**14,
        r=8,
        p=1,
        dklen=32,
    )
    return f"scrypt$16384$8$1${salt.hex()}${derived.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        algorithm, n, r, p, salt_hex, hash_hex = stored.split("$")
        if algorithm != "scrypt":
            return False
        derived = hashlib.scrypt(
            password.encode(),
            salt=bytes.fromhex(salt_hex),
            n=int(n),
            r=int(r),
            p=int(p),
            dklen=len(bytes.fromhex(hash_hex)),
        )
        return hmac.compare_digest(derived, bytes.fromhex(hash_hex))
    except Exception:  # noqa: BLE001 - malformed hash is simply invalid
        return False


def fail(status: int, code: str, message: str) -> None:
    raise HTTPException(status_code=status, detail={"message": message, "code": code})


def current_user(authorization: str | None = Header(default=None)) -> dict[str, Any]:
    if not authorization or not authorization.startswith("Bearer "):
        fail(401, "UNAUTHENTICATED", "Sign in is required.")
    try:
        payload = decode_token(authorization.removeprefix("Bearer ").strip())
    except ValueError:
        fail(401, "INVALID_TOKEN", "The session is invalid or expired.")

    with db() as connection:
        user = connection.execute(
            """
            SELECT user_id, full_name, email, phone_number, user_role, is_active, created_date
            FROM users
            WHERE user_id = %s
            """,
            (payload["sub"],),
        ).fetchone()

    if user is None or not user["is_active"]:
        fail(401, "INACTIVE_USER", "This account is not active.")
    return user


def optional_user(authorization: str | None = Header(default=None)) -> dict[str, Any] | None:
    if not authorization or not authorization.startswith("Bearer "):
        return None
    try:
        payload = decode_token(authorization.removeprefix("Bearer ").strip())
    except ValueError:
        return None
    with db() as connection:
        user = connection.execute(
            """
            SELECT user_id, full_name, email, phone_number, user_role, is_active, created_date
            FROM users
            WHERE user_id = %s
            """,
            (payload["sub"],),
        ).fetchone()
    if user is None or not user["is_active"]:
        return None
    return user


def require_admin(user: dict[str, Any]) -> None:
    if user["user_role"] != "ADMIN":
        fail(403, "FORBIDDEN", "Administrator access is required.")


def ensure_wallet(user_id: Any) -> None:
    with db() as connection:
        connection.execute(
            """
            INSERT INTO wallets (user_id, point_balance)
            VALUES (%s, 0)
            ON CONFLICT (user_id) DO NOTHING
            """,
            (user_id,),
        )


def money(value: Any) -> int:
    return int(round(float(value or 0)))


def points_for(amount_mmk: int) -> int:
    return int(math.floor(amount_mmk / (100000 * POINTS_PER_100K_MMK)))


# ---------------------------------------------------------------------------
# Response builders
# ---------------------------------------------------------------------------


def module_row(row: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(row["module_id"]),
        "moduleId": str(row["module_id"]),
        "name": row["module_name"],
        "order": int(row["module_order"]),
        "progressPercent": float(row.get("progress_percent") or 0),
        "isCompleted": bool(row.get("is_completed") or False),
    }


def enrollment_summary(connection: psycopg.Connection, enrollment_id: Any) -> dict[str, Any] | None:
    row = connection.execute(
        """
        SELECT e.enrollment_id, e.user_id, e.course_id, e.enrollment_status AS enrollment_status,
               e.payment_id, e.approval_id, e.enrolled_date,
               p.payment_status, p.course_amount, p.earn_points, p.payment_reference,
               a.approval_status AS approval_status
        FROM enrollments e
        LEFT JOIN payments p ON p.payment_id = e.payment_id
        LEFT JOIN approvals a ON a.approval_id = e.approval_id
        WHERE e.enrollment_id = %s
        """,
        (enrollment_id,),
    ).fetchone()
    if row is None:
        return None

    modules = connection.execute(
        """
        SELECT m.module_id, m.module_name, m.module_order,
               COALESCE(mp.progress_percent, 0) AS progress_percent,
               COALESCE(mp.is_completed, false) AS is_completed
        FROM course_modules m
        LEFT JOIN module_progress mp
          ON mp.module_id = m.module_id AND mp.enrollment_id = %s
        WHERE m.course_id = %s AND m.is_active
        ORDER BY m.module_order
        """,
        (enrollment_id, row["course_id"]),
    ).fetchall()

    overall = connection.execute(
        """
        SELECT COALESCE(AVG(progress_percent), 0)::float AS progress_percent
        FROM module_progress
        WHERE enrollment_id = %s
        """,
        (enrollment_id,),
    ).fetchone()["progress_percent"]

    return {
        "id": str(row["enrollment_id"]),
        "enrollmentId": str(row["enrollment_id"]),
        "courseId": str(row["course_id"]),
        "status": row["enrollment_status"],
        "paymentStatus": row["payment_status"],
        "approvalStatus": row["approval_status"],
        "paymentReference": row["payment_reference"],
        "paymentId": str(row["payment_id"]) if row["payment_id"] else None,
        "approvalId": str(row["approval_id"]) if row["approval_id"] else None,
        "progressPercent": float(overall or 0),
        "enrolledAt": row["enrolled_date"].isoformat() if row["enrolled_date"] else None,
        "modules": [module_row(item) for item in modules],
    }


def course_item(connection: psycopg.Connection, row: dict[str, Any], enrollment: dict[str, Any] | None) -> dict[str, Any]:
    modules = connection.execute(
        """
        SELECT module_id, module_name, module_order
        FROM course_modules
        WHERE course_id = %s AND is_active
        ORDER BY module_order
        """,
        (row["course_id"],),
    ).fetchall()
    return {
        "id": str(row["course_id"]),
        "courseId": str(row["course_id"]),
        "title": row["course_name"],
        "description": row["description"],
        "amountMMK": money(row["course_amount"]),
        "amount": money(row["course_amount"]),
        "earnPoints": points_for(money(row["course_amount"])),
        "modules": [
            {
                "id": str(item["module_id"]),
                "moduleId": str(item["module_id"]),
                "name": item["module_name"],
                "order": int(item["module_order"]),
            }
            for item in modules
        ],
        "enrollment": enrollment,
    }


def payment_json(row: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(row["payment_id"]),
        "paymentId": str(row["payment_id"]),
        "courseId": str(row["course_id"]),
        "amountMMK": money(row["course_amount"]),
        "earnPoints": int(row["earn_points"]),
        "method": row["payment_method"],
        "status": row["payment_status"],
        "reference": row["payment_reference"],
        "paymentDate": row["payment_date"].isoformat() if row["payment_date"] else None,
        "createdAt": row["created_date"].isoformat() if row["created_date"] else None,
    }


def approval_json(row: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(row["approval_id"]),
        "approvalId": str(row["approval_id"]),
        "paymentId": str(row["payment_id"]),
        "status": row["approval_status"],
        "approvedBy": row["approved_by"],
        "approvalDate": row["approval_date"].isoformat() if row["approval_date"] else None,
        "remarks": row["remarks"],
    }


def wallet_json(connection: psycopg.Connection, user_id: Any) -> dict[str, Any]:
    wallet = connection.execute(
        "SELECT wallet_id, point_balance, updated_date FROM wallets WHERE user_id = %s",
        (user_id,),
    ).fetchone()
    if wallet is None:
        connection.execute(
            "INSERT INTO wallets (user_id, point_balance) VALUES (%s, 0)",
            (user_id,),
        )
        wallet = connection.execute(
            "SELECT wallet_id, point_balance, updated_date FROM wallets WHERE user_id = %s",
            (user_id,),
        ).fetchone()

    transactions = connection.execute(
        """
        SELECT transaction_id, transaction_type, points, description, payment_id, created_date
        FROM wallet_transactions
        WHERE wallet_id = %s
        ORDER BY created_date DESC
        LIMIT 50
        """,
        (wallet["wallet_id"],),
    ).fetchall()

    return {
        "userId": str(user_id),
        "points": int(wallet["point_balance"]),
        "currency": "ROM",
        "updatedAt": wallet["updated_date"].isoformat() if wallet["updated_date"] else None,
        "transactions": [
            {
                "id": str(item["transaction_id"]),
                "type": item["transaction_type"],
                "points": int(item["points"]),
                "description": item["description"],
                "paymentId": str(item["payment_id"]) if item["payment_id"] else None,
                "createdAt": item["created_date"].isoformat() if item["created_date"] else None,
            }
            for item in transactions
        ],
    }


# ---------------------------------------------------------------------------
# App
# ---------------------------------------------------------------------------


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


app = FastAPI(title="ROM Dynamics Learn API", version="1.0.0", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=[
        origin.strip()
        for origin in os.getenv(
            "CORS_ORIGINS",
            "http://localhost:3000,http://127.0.0.1:3000,http://localhost:3001",
        ).split(",")
        if origin.strip()
    ],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/health")
def health() -> dict[str, str]:
    with db() as connection:
        connection.execute("SELECT 1").fetchone()
    return {"status": "ok", "service": "academy", "database": "ok"}


@app.post("/auth/signup")
def signup(payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    full_name = str(payload.get("full_name") or payload.get("name") or "").strip()
    email = str(payload.get("email") or "").strip().lower()
    password = str(payload.get("password") or "")

    if not full_name:
        fail(422, "NAME_REQUIRED", "Full name is required.")
    if "@" not in email or "." not in email.split("@")[-1]:
        fail(422, "EMAIL_INVALID", "A valid email address is required.")
    if len(password) < 8:
        fail(422, "PASSWORD_TOO_SHORT", "Password must be at least 8 characters.")

    with db() as connection:
        existing = connection.execute(
            "SELECT user_id FROM users WHERE email = %s",
            (email,),
        ).fetchone()
        if existing is not None:
            fail(409, "EMAIL_EXISTS", "An account with this email already exists.")

        user_id = connection.execute(
            """
            INSERT INTO users (full_name, email, user_role, is_active)
            VALUES (%s, %s, 'STUDENT', true)
            RETURNING user_id
            """,
            (full_name, email),
        ).fetchone()["user_id"]
        connection.execute(
            """
            INSERT INTO user_authentication (user_id, password_hash, is_locked)
            VALUES (%s, %s, false)
            """,
            (user_id, hash_password(password)),
        )
        connection.execute(
            "INSERT INTO wallets (user_id, point_balance) VALUES (%s, 0)",
            (user_id,),
        )
        connection.execute(
            """
            INSERT INTO user_login_history (user_id, login_status, ip_address)
            VALUES (%s, 'SUCCESS', %s)
            """,
            (user_id, None),
        )
        user = connection.execute(
            """
            SELECT user_id, full_name, email, phone_number, user_role, is_active, created_date
            FROM users WHERE user_id = %s
            """,
            (user_id,),
        ).fetchone()

    return {
        "user": {
            "id": str(user["user_id"]),
            "fullName": user["full_name"],
            "email": user["email"],
            "role": user["user_role"],
        },
        "token": create_token(user),
    }


@app.post("/auth/signin")
def signin(request: Request, payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    email = str(payload.get("email") or "").strip().lower()
    password = str(payload.get("password") or "")
    ip_address = request.client.host if request and request.client else None

    with db() as connection:
        record = connection.execute(
            """
            SELECT u.user_id, u.full_name, u.email, u.user_role, u.is_active,
                   a.password_hash, a.is_locked
            FROM users u
            JOIN user_authentication a ON a.user_id = u.user_id
            WHERE u.email = %s
            """,
            (email,),
        ).fetchone()

        if record is None:
            fail(401, "INVALID_CREDENTIALS", "Email or password is incorrect.")

        if record["is_locked"]:
            fail(423, "ACCOUNT_LOCKED", "This account is locked. Contact support.")

        if not verify_password(password, record["password_hash"]):
            connection.execute(
                """
                INSERT INTO user_login_history (user_id, login_status, ip_address)
                VALUES (%s, 'FAILED', %s)
                """,
                (record["user_id"], ip_address),
            )
            fail(401, "INVALID_CREDENTIALS", "Email or password is incorrect.")

        connection.execute(
            """
            INSERT INTO user_login_history (user_id, login_status, ip_address)
            VALUES (%s, 'SUCCESS', %s)
            """,
            (record["user_id"], ip_address),
        )
        ensure_wallet(record["user_id"])
        user = connection.execute(
            """
            SELECT user_id, full_name, email, phone_number, user_role, is_active, created_date
            FROM users WHERE user_id = %s
            """,
            (record["user_id"],),
        ).fetchone()

    return {
        "user": {
            "id": str(user["user_id"]),
            "fullName": user["full_name"],
            "email": user["email"],
            "role": user["user_role"],
        },
        "token": create_token(user),
    }


@app.get("/me")
def me(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    return {
        "id": str(user["user_id"]),
        "fullName": user["full_name"],
        "email": user["email"],
        "role": user["user_role"],
    }


@app.get("/courses")
def courses(
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    user = optional_user(authorization)
    with db() as connection:
        rows = connection.execute(
            """
            SELECT course_id, course_name, description, course_amount, is_active, created_date
            FROM courses
            WHERE is_active
            ORDER BY course_amount, course_id
            """,
        ).fetchall()

        items = []
        for row in rows:
            enrollment = None
            if user is not None:
                enrollment_row = connection.execute(
                    """
                    SELECT e.enrollment_id
                    FROM enrollments e
                    WHERE e.user_id = %s AND e.course_id = %s
                    ORDER BY e.enrolled_date DESC
                    LIMIT 1
                    """,
                    (user["user_id"], row["course_id"]),
                ).fetchone()
                if enrollment_row is not None:
                    enrollment = enrollment_summary(connection, enrollment_row["enrollment_id"])
            items.append(course_item(connection, row, enrollment))

    return {"items": items}


@app.get("/courses/{slug}")
def course_detail(slug: str, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    user = optional_user(authorization)
    with db() as connection:
        row = connection.execute(
            """
            SELECT course_id, course_name, description, course_amount, is_active, created_date
            FROM courses
            WHERE is_active AND (course_id::text = %s OR course_name = %s)
            """,
            (slug, slug),
        ).fetchone()
        if row is None:
            fail(404, "COURSE_NOT_FOUND", "The requested course does not exist.")

        enrollment = None
        if user is not None:
            enrollment_row = connection.execute(
                """
                SELECT e.enrollment_id
                FROM enrollments e
                WHERE e.user_id = %s AND e.course_id = %s
                ORDER BY e.enrolled_date DESC
                LIMIT 1
                """,
                (user["user_id"], row["course_id"]),
            ).fetchone()
            if enrollment_row is not None:
                enrollment = enrollment_summary(connection, enrollment_row["enrollment_id"])

        return course_item(connection, row, enrollment)


@app.post("/checkout")
def checkout(
    payload: dict[str, Any] = Body(...),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    course_id = str(payload.get("courseId") or payload.get("course_id") or "")
    payment_method = str(payload.get("paymentMethod") or payload.get("payment_method") or "MOBILE_PAYMENT")

    with db() as connection:
        course = connection.execute(
            "SELECT course_id, course_name, course_amount, is_active FROM courses WHERE course_id = %s",
            (course_id,),
        ).fetchone()
        if course is None or not course["is_active"]:
            fail(404, "COURSE_NOT_FOUND", "The requested course does not exist.")

        existing = connection.execute(
            """
            SELECT e.enrollment_id, e.enrollment_status AS enrollment_status,
                   p.payment_status, p.payment_id, a.approval_status AS approval_status
            FROM enrollments e
            LEFT JOIN payments p ON p.payment_id = e.payment_id
            LEFT JOIN approvals a ON a.approval_id = e.approval_id
            WHERE e.user_id = %s AND e.course_id = %s
            ORDER BY e.enrolled_date DESC
            LIMIT 1
            """,
            (user["user_id"], course["course_id"]),
        ).fetchone()

        if existing is not None:
            if existing["enrollment_status"] == "SUCCESS":
                fail(409, "ALREADY_ENROLLED", "You already have access to this course.")
            if (
                existing["enrollment_status"] == "PENDING"
                and existing["payment_status"] == "PENDING"
            ):
                payment = connection.execute(
                    "SELECT * FROM payments WHERE payment_id = %s",
                    (existing["payment_id"],),
                ).fetchone()
                approval = connection.execute(
                    "SELECT * FROM approvals WHERE approval_id = (SELECT approval_id FROM enrollments WHERE enrollment_id = %s)",
                    (existing["enrollment_id"],),
                ).fetchone()
                enrollment = connection.execute(
                    "SELECT * FROM enrollments WHERE enrollment_id = %s",
                    (existing["enrollment_id"],),
                ).fetchone()
                return {
                    "payment": payment_json(payment),
                    "approval": approval_json(approval),
                    "enrollment": enrollment_summary(connection, enrollment["enrollment_id"]),
                    "wallet": wallet_json(connection, user["user_id"]),
                }

        amount_mmk = money(course["course_amount"])
        earn_points = points_for(amount_mmk)
        reference = f"PAY-{uuid.uuid4().hex[:12].upper()}"

        payment_id = connection.execute(
            """
            INSERT INTO payments
              (user_id, course_id, course_amount, earn_points, payment_method, payment_status, payment_reference)
            VALUES (%s, %s, %s, %s, %s, 'PENDING', %s)
            RETURNING payment_id
            """,
            (user["user_id"], course["course_id"], amount_mmk, earn_points, payment_method, reference),
        ).fetchone()["payment_id"]

        approval_id = connection.execute(
            """
            INSERT INTO approvals (payment_id, approval_status)
            VALUES (%s, 'PENDING')
            RETURNING approval_id
            """,
            (payment_id,),
        ).fetchone()["approval_id"]

        enrollment_id = connection.execute(
            """
            INSERT INTO enrollments (user_id, course_id, payment_id, approval_id, enrollment_status)
            VALUES (%s, %s, %s, %s, 'PENDING')
            RETURNING enrollment_id
            """,
            (user["user_id"], course["course_id"], payment_id, approval_id),
        ).fetchone()["enrollment_id"]

        modules = connection.execute(
            "SELECT module_id FROM course_modules WHERE course_id = %s AND is_active ORDER BY module_order",
            (course["course_id"],),
        ).fetchall()
        for module in modules:
            connection.execute(
                """
                INSERT INTO module_progress (enrollment_id, module_id, progress_percent, is_completed)
                VALUES (%s, %s, 0, false)
                """,
                (enrollment_id, module["module_id"]),
            )

        payment = connection.execute("SELECT * FROM payments WHERE payment_id = %s", (payment_id,)).fetchone()
        approval = connection.execute("SELECT * FROM approvals WHERE approval_id = %s", (approval_id,)).fetchone()
        enrollment = connection.execute("SELECT * FROM enrollments WHERE enrollment_id = %s", (enrollment_id,)).fetchone()

        return {
            "payment": payment_json(payment),
            "approval": approval_json(approval),
            "enrollment": enrollment_summary(connection, enrollment_id),
            "wallet": wallet_json(connection, user["user_id"]),
        }


@app.post("/payments/{payment_id}/success")
def payment_success(
    payment_id: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Simulate the payment gateway confirming a pending payment."""
    with db() as connection:
        payment = connection.execute(
            """
            SELECT p.*, e.enrollment_id, e.enrollment_status AS enrollment_status, e.approval_id
            FROM payments p
            LEFT JOIN enrollments e ON e.payment_id = p.payment_id
            WHERE p.payment_id = %s AND p.user_id = %s
            """,
            (payment_id, user["user_id"]),
        ).fetchone()
        if payment is None:
            fail(404, "PAYMENT_NOT_FOUND", "The payment was not found.")

        if payment["payment_status"] == "SUCCESS":
            approval = connection.execute(
                "SELECT * FROM approvals WHERE approval_id = %s",
                (payment["approval_id"],),
            ).fetchone()
            return {
                "payment": payment_json(payment),
                "approval": approval_json(approval) if approval else None,
                "enrollment": enrollment_summary(connection, payment["enrollment_id"]),
                "wallet": wallet_json(connection, user["user_id"]),
            }

        if payment["payment_status"] not in ("PENDING", "FAILED"):
            fail(409, "INVALID_PAYMENT_STATE", "This payment cannot be confirmed now.")

        approval = connection.execute(
            "SELECT * FROM approvals WHERE approval_id = %s",
            (payment["approval_id"],),
        ).fetchone()
        if approval is not None and approval["approval_status"] == "REJECTED":
            fail(409, "APPROVAL_REJECTED", "This payment was rejected and cannot be confirmed.")

        connection.execute(
            """
            UPDATE payments
            SET payment_status = 'SUCCESS', payment_date = NOW()
            WHERE payment_id = %s
            """,
            (payment_id,),
        )

        if int(payment["earn_points"]) > 0:
            existing = connection.execute(
                """
                SELECT transaction_id FROM wallet_transactions
                WHERE payment_id = %s AND transaction_type = 'CREDIT'
                """,
                (payment_id,),
            ).fetchone()
            if existing is None:
                connection.execute(
                    """
                    INSERT INTO wallet_transactions (wallet_id, payment_id, transaction_type, points, description)
                    SELECT w.wallet_id, %s, 'CREDIT', %s, 'Course purchase points'
                    FROM wallets w WHERE w.user_id = %s
                    """,
                    (payment_id, int(payment["earn_points"]), user["user_id"]),
                )
                connection.execute(
                    """
                    UPDATE wallets
                    SET point_balance = point_balance + %s, updated_date = NOW()
                    WHERE user_id = %s
                    """,
                    (int(payment["earn_points"]), user["user_id"]),
                )

        updated_payment = connection.execute(
            "SELECT * FROM payments WHERE payment_id = %s",
            (payment_id,),
        ).fetchone()
        updated_approval = connection.execute(
            "SELECT * FROM approvals WHERE approval_id = %s",
            (payment["approval_id"],),
        ).fetchone()

        return {
            "payment": payment_json(updated_payment),
            "approval": approval_json(updated_approval) if updated_approval else None,
            "enrollment": enrollment_summary(connection, payment["enrollment_id"]),
            "wallet": wallet_json(connection, user["user_id"]),
        }


@app.get("/wallet")
def wallet(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    with db() as connection:
        return wallet_json(connection, user["user_id"])


@app.get("/enrollments")
def enrollments(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    with db() as connection:
        rows = connection.execute(
            """
            SELECT enrollment_id
            FROM enrollments
            WHERE user_id = %s
            ORDER BY enrolled_date DESC
            """,
            (user["user_id"],),
        ).fetchall()
        items = [
            summary
            for row in rows
            if (summary := enrollment_summary(connection, row["enrollment_id"])) is not None
        ]
    return {"items": items}


@app.post("/enrollments/{enrollment_id}/modules/{module_id}/progress")
def update_progress(
    enrollment_id: str,
    module_id: str,
    payload: dict[str, Any] = Body(...),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    percent = payload.get("percent")
    if percent is None:
        fail(422, "PERCENT_REQUIRED", "Progress percent is required.")
    try:
        percent_value = float(percent)
    except (TypeError, ValueError):
        fail(422, "INVALID_PERCENT", "Progress percent must be a number.")
    if percent_value < 0 or percent_value > 100:
        fail(422, "INVALID_PERCENT", "Progress percent must be between 0 and 100.")

    with db() as connection:
        enrollment = connection.execute(
            """
            SELECT e.enrollment_id, e.course_id, e.enrollment_status AS enrollment_status
            FROM enrollments e
            WHERE e.enrollment_id = %s AND e.user_id = %s
            """,
            (enrollment_id, user["user_id"]),
        ).fetchone()
        if enrollment is None:
            fail(404, "ENROLLMENT_NOT_FOUND", "Enrollment not found.")

        module = connection.execute(
            """
            SELECT module_id
            FROM course_modules
            WHERE module_id = %s AND course_id = %s AND is_active
            """,
            (module_id, enrollment["course_id"]),
        ).fetchone()
        if module is None:
            fail(404, "MODULE_NOT_FOUND", "The module does not belong to this course.")

        connection.execute(
            """
            INSERT INTO module_progress
              (enrollment_id, module_id, progress_percent, is_completed, last_access_date)
            VALUES (%s, %s, %s, %s, NOW())
            ON CONFLICT (enrollment_id, module_id)
            DO UPDATE SET
              progress_percent = EXCLUDED.progress_percent,
              is_completed = EXCLUDED.is_completed,
              last_access_date = NOW(),
              updated_date = NOW()
            """,
            (enrollment_id, module_id, percent_value, percent_value >= 100),
        )

        summary = enrollment_summary(connection, enrollment_id)
        assert summary is not None
        return summary


@app.get("/admin/approvals")
def list_approvals(
    status: str | None = None,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    require_admin(user)

    where = "WHERE 1 = 1"
    params: list[Any] = []
    if status:
        where += " AND a.approval_status = %s"
        params.append(status)

    with db() as connection:
        rows = connection.execute(
            f"""
            SELECT a.approval_id, a.approval_status, a.approved_by, a.approval_date, a.remarks,
                   p.payment_id, p.course_amount, p.earn_points, p.payment_method,
                   p.payment_status, p.payment_reference, p.created_date,
                   c.course_id, c.course_name,
                   u.user_id, u.full_name, u.email
            FROM approvals a
            JOIN payments p ON p.payment_id = a.payment_id
            JOIN courses c ON c.course_id = p.course_id
            JOIN users u ON u.user_id = p.user_id
            {where}
            ORDER BY a.created_date DESC
            """,
            params,
        ).fetchall()

        items = []
        for row in rows:
            items.append(
                {
                    "id": str(row["approval_id"]),
                    "approvalId": str(row["approval_id"]),
                    "status": row["approval_status"],
                    "approvedBy": row["approved_by"],
                    "approvalDate": row["approval_date"].isoformat() if row["approval_date"] else None,
                    "remarks": row["remarks"],
                    "payment": {
                        "id": str(row["payment_id"]),
                        "paymentId": str(row["payment_id"]),
                        "courseId": str(row["course_id"]),
                        "courseName": row["course_name"],
                        "amountMMK": money(row["course_amount"]),
                        "earnPoints": int(row["earn_points"]),
                        "method": row["payment_method"],
                        "status": row["payment_status"],
                        "reference": row["payment_reference"],
                        "createdAt": row["created_date"].isoformat() if row["created_date"] else None,
                    },
                    "user": {
                        "id": str(row["user_id"]),
                        "fullName": row["full_name"],
                        "email": row["email"],
                    },
                }
            )

    return {"items": items}


@app.post("/admin/approvals/{approval_id}/approve")
def approve_approval(
    approval_id: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    require_admin(user)

    with db() as connection:
        approval = connection.execute(
            "SELECT * FROM approvals WHERE approval_id = %s",
            (approval_id,),
        ).fetchone()
        if approval is None:
            fail(404, "APPROVAL_NOT_FOUND", "The approval was not found.")
        if approval["approval_status"] != "PENDING":
            fail(409, "INVALID_APPROVAL_STATE", "This approval is no longer pending.")

        connection.execute(
            """
            UPDATE approvals
            SET approval_status = 'APPROVED', approved_by = %s, approval_date = NOW()
            WHERE approval_id = %s
            """,
            (str(user["user_id"]), approval_id),
        )
        connection.execute(
            """
            UPDATE enrollments
            SET enrollment_status = 'SUCCESS', enrolled_date = NOW()
            WHERE approval_id = %s
            """,
            (approval_id,),
        )

        updated = connection.execute("SELECT * FROM approvals WHERE approval_id = %s", (approval_id,)).fetchone()
        enrollment = connection.execute(
            "SELECT * FROM enrollments WHERE approval_id = %s",
            (approval_id,),
        ).fetchone()
        return {
            "approval": approval_json(updated),
            "enrollment": enrollment_summary(connection, enrollment["enrollment_id"]),
            "wallet": wallet_json(connection, enrollment["user_id"]),
        }


@app.post("/admin/approvals/{approval_id}/reject")
def reject_approval(
    approval_id: str,
    payload: dict[str, Any] = Body(default={}),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    require_admin(user)
    remarks = str(payload.get("remarks") or "")

    with db() as connection:
        approval = connection.execute(
            "SELECT * FROM approvals WHERE approval_id = %s",
            (approval_id,),
        ).fetchone()
        if approval is None:
            fail(404, "APPROVAL_NOT_FOUND", "The approval was not found.")
        if approval["approval_status"] != "PENDING":
            fail(409, "INVALID_APPROVAL_STATE", "This approval is no longer pending.")

        connection.execute(
            """
            UPDATE approvals
            SET approval_status = 'REJECTED', approved_by = %s, approval_date = NOW(), remarks = %s
            WHERE approval_id = %s
            """,
            (str(user["user_id"]), remarks, approval_id),
        )
        connection.execute(
            """
            UPDATE enrollments
            SET enrollment_status = 'REJECTED'
            WHERE approval_id = %s
            """,
            (approval_id,),
        )
        payment = connection.execute(
            "SELECT * FROM payments WHERE payment_id = %s",
            (approval["payment_id"],),
        ).fetchone()
        if payment is not None and payment["payment_status"] == "PENDING":
            connection.execute(
                "UPDATE payments SET payment_status = 'CANCELLED' WHERE payment_id = %s",
                (payment["payment_id"],),
            )

        updated = connection.execute("SELECT * FROM approvals WHERE approval_id = %s", (approval_id,)).fetchone()
        enrollment = connection.execute(
            "SELECT * FROM enrollments WHERE approval_id = %s",
            (approval_id,),
        ).fetchone()
        return {
            "approval": approval_json(updated),
            "enrollment": enrollment_summary(connection, enrollment["enrollment_id"]),
        }