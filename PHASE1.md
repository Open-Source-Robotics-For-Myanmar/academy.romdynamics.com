# Phase 1 — user, sign up, sign in, Telegram notification

## Scope

This slice starts only the user/authentication path:

- password sign up
- password sign in
- login history in PostgreSQL (success and failed attempts)
- JWT access token
- Telegram notification for successful sign up / sign in

Out of scope for this slice: Google ID-token/OAuth verification, email delivery,
courses, payments, wallets, admin features, and Redis.

## Services

Container and Compose service names use the folder names from
`00_api_services_containers/`:

| Service / container | Port |
| --- | --- |
| `00_nginx_proxy` | host `80` and `18080` → container `80` |
| `01_postgres_sql_database` | internal `5432` |
| `03_user_authentication` | internal `8000` |
| `06_telegram_bot_monitoring_api_logs` | internal `8000` |

No Redis service is defined or used.

## Run

```bash
./deploy.sh
# or: docker compose up -d --build
docker compose ps
```

`deploy.sh` creates `.env` from `.env.example` when missing and builds images
before starting, which avoids reusing old images after `git pull`.

Gateway: `http://127.0.0.1:80` (also `http://127.0.0.1:18080`)

The host Apache2 default page was occupying port 80. It was stopped so the
phase 1 nginx can own `localhost:80`; `18080` remains available as an alias.

Auth endpoints:

- `GET  /api/auth/health`
- `POST /api/auth/signup`
- `POST /api/auth/signin`
- `GET  /api/auth/me` (Bearer token)
- `GET  /api/auth/docs`

Telegram service:

- `GET  /api/telegram-bot/health`
- `POST /api/telegram-bot/notify` (internal use by auth)

The auth service calls the Telegram service after a committed sign-up/sign-in.
Notification failure is logged but does not fail the authentication request.

## Local test data

`.env` contains local development values. `TELEGRAM_API_BASE` points at a local
mock Bot API on `http://host.docker.internal:18081` for this verification run.
For a real Telegram bot, set `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` and
point `TELEGRAM_API_BASE` at `https://api.telegram.org`.

Reset the phase 1 database with:

```bash
docker compose down -v
```

This deletes only `romdynamics-phase1_phase1_postgres_data`.

## Verification performed

- `docker compose config` passes.
- All four containers are healthy; `docker ps` shows only the four phase 1
  containers running (the old `rom-learn` stack was stopped, including Redis).
- `GET /api/auth/health` → 200, database `ok`.
- `POST /api/auth/signup` → 201, returns a token and safe user fields only.
- `POST /api/auth/signin` with correct password → 200 and token.
- `GET /api/auth/me` with token → 200; without token → 401.
- Duplicate signup → 409.
- Wrong password → 401 and a `SIGNIN_FAILED` row.
- Five failed sign-ins are followed by `429 Too Many Requests` with
  `Retry-After`; the correct password is also blocked during that window.
- PostgreSQL contains `01_user_authentication_table` and
  `21_user_login_history_table` with the expected rows.
- The Telegram mock Bot API received successful sign-up/sign-in notifications;
  failed and rate-limited attempts did not send notifications.

No git commit was created.
