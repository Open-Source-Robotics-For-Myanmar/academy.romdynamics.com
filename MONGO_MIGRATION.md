# PostgreSQL → MongoDB migration contract

Both databases move to MongoDB. Every Python service uses **pymongo** only.
No `psycopg`, no SQL strings, no `pg_dump`/`pg_restore` anywhere in the app code.

## Names (folder = image tag = container/service stem, per AGENTS.md)

| Old | New |
|---|---|
| `00_api_services_containers/01_postgres_sql_database` | `00_api_services_containers/01_mongo_database` |
| `00_api_services_containers/13_admin_postgres_sql_database` | `00_api_services_containers/13_admin_mongo_database` |
| service `01_postgres_sql_database` | `01_mongo_database` |
| service `13_admin_postgres_sql_database` | `13_admin_mongo_database` |
| image `romrobotics/academy:01_postgres_sql_database` | `romrobotics/academy:01_mongo_database` |
| image `romrobotics/academy:13_admin_postgres_sql_database` | `romrobotics/academy:13_admin_mongo_database` |

Compose volumes: `phase1_mongo_data`, `phase1_admin_mongo_data`.

## Connection settings

- `DATABASE_URL` = `mongodb://romdynamics:<password>@01_mongo_database:27017/romdynamics?authSource=admin`
- `ADMIN_DATABASE_URL` = `mongodb://romdynamics_admin:<password>@13_admin_mongo_database:27017/romdynamics_admin?authSource=admin`
- `STUDENT_DATABASE_URL` / `ADMIN_DATABASE_URL` in service 12 keep the same meaning but hold `mongodb://` URIs.
- `.env.example` uses `MONGO_DB`, `MONGO_USER`, `MONGO_PASSWORD`, `ADMIN_MONGO_DB`, `ADMIN_MONGO_USER`, `ADMIN_MONGO_PASSWORD`, `MONGO_HOST_BIND`, `MONGO_HOST_PORT` (default 27017).
- Mongo root credentials are created by the official image from `MONGO_INITDB_ROOT_USERNAME` / `MONGO_INITDB_ROOT_PASSWORD`; clients must pass `authSource=admin`.

## Shared helper — `00_api_services_containers/shared/db.py`

Mounted read-only into every DB-using service as `/app/db.py`. Public API:

```python
from db import get_db, next_id, utcnow

db = get_db()                       # DATABASE_URL (student DB)
admindb = get_db(env="ADMIN_DATABASE_URL")   # admin DB
get_db("mongodb://…/dbname")        # explicit URI
next_id(db, "users")                # monotonic int via db["counters"]
utcnow()                            # timezone-aware UTC datetime
```

`get_db()` returns a `pymongo.database.Database`. `next_id()` uses
`find_one_and_update({"_id": name}, {"$inc": {"seq": 1}}, upsert=True,
return_document=True)` and returns an `int`.

## Collections (old table → new collection)

| Old table | Collection | Notes |
|---|---|---|
| `02_course_table` | `courses` | docs: `{slug, data}`, `data` keeps the old JSON shape (slug, course_id, title, fees, outline, availability …) |
| `01_user_authentication_table` | `users` | numeric `id`, `email` unique, bcrypt `password_hash`, role, is_active, profile fields |
| `22_auth_sessions` | `auth_sessions` | `id` = UUID string, `user_id`, `expires_at`, `revoked_at` |
| `21_user_login_history_table` | `login_history` | numeric `id` from `next_id(db, "login_history")` |
| `23_password_help_requests` | `password_help_requests` | numeric `id` |
| `24_user_profile_change_table` | `profile_changes` | numeric `id`, `user_id`, `field`, old/new value, changed_at |
| `07_student_wallet_currency` | `wallet_rates` | numeric `id`, `mmk_per_pcd` stored as `float` for arithmetic, `set_by`, `created_at` |
| `04_courses_payment_table` | `course_payments` | `id` = UUID string, `user_id` numeric, `course_slug`, `fee` dict, `amount_mmk`, `rate_id`, `pcd`, `status`, `transaction_id`, `screenshot_path` |
| `05_admin_payment_approval_table` | `payment_approvals` | `payment_id`, `admin_id`, `telegram_user_id`, `decision`, `reviewed_at` |
| `06_student_wallet_table` | `wallets` | `payment_id` (unique), `user_id`, `pcd`, `created_at` |
| `11_admin_table` | `admins` | numeric `id`, `email`, `password_hash`, `is_active`, timestamps |
| `11_admin_sessions` | `admin_sessions` | UUID string `id`, `admin_id`, `expires_at`, `revoked_at` |
| `11_admin_login_history` | `admin_login_history` | numeric `id` |

Create indexes at startup with `create_index` (idempotent): unique on
`courses.slug`, `users.email`, `admins.email`, `wallets.payment_id`,
`course_payments.transaction_id` (partial where present), descending indexes
on history/session lookups.

## Rewriting rules

1. Preserve every FastAPI route, path, method, status code, error message and
   response JSON shape. Only the storage layer changes.
2. Replace SQL joins with explicit lookups in Python. Replace transactions with
  Mongo operations; when several writes must be atomic, use a single document
  update where possible or accept the existing best-effort semantics.
3. Store datetimes as timezone-aware Python `datetime`; store UUIDs as strings.
4. `Decimal` values become `float` when stored; convert back to `Decimal` only
   if response formatting requires it.
5. No service may import `psycopg` or shell out to Postgres binaries.
6. Backups/admin export use JSON via `bson.json_util` (`dumps`/`loads`), extension `.json`.
7. Keep `app` object names and root_path unchanged so nginx routes keep working.

## Course seeding

`01_mongo_database/seed_courses.py` parses the two Markdown files
(`01_Courses_video_list.md`, `02_diploma_courses.md`) into one document per
`## <id> <title>` section:

```
{ "slug": <slug>, "data": { "slug", "course_id", "title", "source_file",
  "availability": "contact_to_confirm", "fees": [], "outline": { … } } }
```

Seeding is idempotent (`replace_one` with `upsert=True`) so existing admin
edits to `outline` are preserved. `02_courses` calls the seeder on startup
(the file is mounted read-only, same pattern as the old `table.sql`).
