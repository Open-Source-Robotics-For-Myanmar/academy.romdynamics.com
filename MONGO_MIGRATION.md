# MongoDB data layout

The application uses MongoDB through `pymongo`. Compose service names, image
tags and database folders follow the folder names:

- `01_mongo_database` → `romrobotics/academy:01_mongo_database`
- `13_admin_mongo_database` → `romrobotics/academy:13_admin_mongo_database`

Staging containers use the `staging_` prefix; development containers use
`development_`. MongoDB data is stored in `phase1_mongo_data` and
`phase1_admin_mongo_data`.

## Connections

- Student database: `DATABASE_URL`, default database `romdynamics`.
- Admin database: `ADMIN_DATABASE_URL`, default database `romdynamics_admin`.
- Both use the MongoDB root credentials configured by the respective
  `MONGO_USER`/`MONGO_PASSWORD` and `ADMIN_MONGO_USER`/`ADMIN_MONGO_PASSWORD`
  environment variables.

The shared helper at `00_api_services_containers/shared/db.py` provides
`get_db()`, `next_id()` and `utcnow()`. The helper caches Mongo clients and uses
the database name from the connection URI.

Containers run with `TZ=UTC`; stored timestamps and API timestamp strings use
UTC. Student and admin Flutter clients convert these timestamps to the browser
device's local timezone for display.

## Collections

The student database has `courses`, `users`, `auth_sessions`, `login_history`,
`password_help_requests`, `profile_changes`, `wallet_rates`, `course_payments`,
`payment_approvals`, `wallets`, and `counters`.

The admin database has `admins`, `admin_sessions`, `admin_login_history`, and
`counters`.

Services create their indexes idempotently at startup. Course documents use a
`{slug, data}` shape; the existing portal API reads the course fields from
`data`.

## Course seeding

`00_api_services_containers/01_mongo_database/seed_courses.py` reads one
Markdown file per course from `database_design/mongodb_database_design_v1/
01_courses/` and `02_diploma_courses/`. The YAML front matter stores course
metadata; nested headings and numbered filenames form the outline. The Admin
Courses page writes these source files and then synchronizes the MongoDB
`courses` collection. See `COURSE_EDITING.md` for the template.

## Backups

The admin management API exports and restores MongoDB collections as Extended
JSON (`.json`) using `bson.json_util`.
