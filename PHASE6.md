# Phase 6 student portal

## Deploy

Use the repository root. The checked-in student build is served from `01_student_landing_webapp/public/`. Rebuild it with `01_student_landing_webapp/build.sh` after editing Flutter.

Set `APP_ENV=staging` or `APP_ENV=production` in `.env` and run `./deploy.sh`. See [the gateway guide](00_api_services_containers/00_nginx_proxy/README.md) for the certificate paths. Staging uses plain HTTP on port 80. Use synthetic accounts and test receipts there. Keep the test database separate from production. Configure strong, unique PostgreSQL and authentication secrets before a fresh installation.

## Which SQL runs

[table.sql](00_api_services_containers/01_postgres_sql_database/database_design/postgresql_database_design_v1/table.sql) contains the schema, initial 5,000 MMK per PCD rate and 25 course documents.

- A fresh PostgreSQL image includes the file at `/docker-entrypoint-initdb.d/10-table.sql`.
- The `02_courses` service runs the mounted file at startup in a transaction for both new and existing volumes. Restart this service after changing the SQL. The auth and payment services wait for catalogue readiness. Existing users, rate changes, review records and ledger entries survive this migration.
- `02_courses/app/catalogue.py` is the Docker entrypoint for courses. The older `app/main.py` is unused.
- The first upgrade invalidates old JWTs without a session ID. Sign in again. Logout revokes the current session. A password change revokes all sessions for that account. Password help records a contact request for staff in `23_password_help_requests`. Staff must verify ownership before acting. No automated email is sent.

## Administrator

Reserve the administrator email with `ADMIN_EMAIL`. On a new installation, create the administrator from the host terminal.

```bash
docker compose exec 03_user_authentication python -m app.provision_admin
```

The prompt accepts a password of 12–72 bytes. The command refuses to overwrite or promote an existing account. Public signup always creates a student. The wallet shows the review queue and exchange rate settings only to an administrator.

## Checkout and approval

1. Select a course, then select **Buy course** for the desired format. Signing in returns to that selection. Closed or unpriced courses have no checkout. A monthly or per-module payment covers one listed unit.
2. The server reads the catalogue fee and latest saved rate and returns a private checkout ID. The quoted amount is calculated in PostgreSQL to four decimal places. A later rate change applies to new checkouts.
3. The payment page displays the two supplied JPEG files. Submit a unique transaction ID and a PNG or JPEG receipt up to 5 MB and 16 megapixels. The payment service re-encodes the image under a random name inside `00_api_services_containers/01_postgres_sql_database/assets_storage/`. The database stores only its filename. Set `UPLOAD_UID` and `UPLOAD_GID` to match the directory owner. Restrict access to this folder and back it up separately from PostgreSQL.
4. Approved payments add PCD to the student ledger. Rejected and pending payments add nothing. Approval uses a database row lock and one ledger entry per payment. Verify the actual transfer before approving. Approval records receipt of payment and wallet credit. It does not debit the wallet or grant course access automatically.

## Telegram

The integration suite uses a disposable mock. For a live installation set `TELEGRAM_BOT_TOKEN`, `TELEGRAM_GROUP_CHAT_ID` (the group that receives notifications), `TELEGRAM_API_BASE=https://api.telegram.org`, and `TELEGRAM_ADMIN_USER_CHAT_ID` in `.env`. The latter is a comma-separated list of numeric private chat IDs allowed to approve payments (for example `123456789,987654321`). Payment review is bound to those user chat IDs only; there is no shared review secret. Keep the bot token out of Git. The administrator must start a private chat with the dedicated bot. The service uses long polling for callbacks. Do not run another update consumer or webhook on the same bot. Redeploy after changing configuration.

When callback review is enabled, the receipt and decision buttons go to the configured private admin chat. Both the sender and chat must match. With callbacks disabled, the monitoring service requests manual review by text. A failed notification leaves the payment pending for administrator review in Wallet.

## Checks

```bash
python3 tests/phase6.py
cd 01_student_landing_webapp/flutter_app
flutter test
flutter analyze --no-fatal-infos
```

The integration test requires Docker Compose, Python 3, and OpenSSL. It builds a separate project without host ports, uses temporary PostgreSQL and receipt storage, verifies both nginx modes with a temporary TLS certificate, exercises sign-in, signup, logout and recovery, and tests mock Telegram approval and rejection. It removes the test containers and their temporary volumes on exit.
