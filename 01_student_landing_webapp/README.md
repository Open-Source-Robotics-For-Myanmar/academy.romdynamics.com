# ROM Dynamics Learn — student landing (Phase 3)

Phase 3 turns the landing experience into a responsive Flutter Material 3
application backed by PostgreSQL. The old hardcoded/static page is replaced by
the Flutter build in `public/`; `02_courses` is the only course data source.

## Architecture

| Piece | Responsibility |
| --- | --- |
| `01_student_landing_webapp` | Flutter web app, nginx static server, health endpoint |
| `02_courses` | FastAPI catalogue; executes `table.sql` on startup and reads `02_course_table` |
| `01_postgres_sql_database` | PostgreSQL with the phase 1 auth tables and `02_course_table` |
| `03_user_authentication` | Phase 1 sign-up/sign-in, JWT, login history, Telegram notification |
| `00_nginx_proxy` | Public gateway; routes `/api/courses/` and `/api/auth/` to their services |

`table.sql` is the single source of truth for course documents. It creates
`02_course_table` and upserts four courses:

- `robotics-engineering` — Professional Robotic Engineering Diploma
- `robotics-developer` — Robotics Developer Class
- `ai-crash-course` — AI Crash Course
- `ai-engineering` — Professional AI Engineering Diploma (temporarily closed)

The old hard-coded catalogue JSON has been removed. Course documents no longer
contain the former lab brand or old source URLs.

## Flutter app

`flutter_app/` is a Material 3 app using the Coursera-inspired blue seed
(`#0056D2`) and a light theme. Responsive behaviour:

- Phone: single-column catalogue, bottom-friendly spacing, off-canvas navigation,
  stacked course detail.
- Tablet: two-column catalogue/detail layouts, larger touch targets.
- Laptop/desktop: constrained reading width, sticky course-detail fee panel,
  sidebar navigation, hover/focus states.

The catalogue is loaded from `/api/courses/`; authentication from
`/api/auth/signup`, `/api/auth/signin` and `/api/auth/me`. The API base is
relative, so the app works behind the nginx gateway. A token is persisted with
`shared_preferences` and restored on startup.

Sign-up and sign-in are functional against `03_user_authentication`. After a
successful sign-in the app returns to the catalogue and shows the signed-in
student. Course detail pages show fees, modules and availability; enrollment is
handled by the academy team, so the app starts an enrollment request/contact
flow rather than pretending a payment or seat was booked.

## Build and run

From the repository root:

```bash
cd 01_student_landing_webapp
./build.sh
cd ../..
docker compose build 01_student_landing_webapp
docker compose up -d 01_student_landing_webapp
```

The Dockerfile serves `public/`; `public/` is the generated Flutter web output.
If you change Flutter code, rebuild `public/` with `flutter build web` and copy
`flutter_app/build/web/*` into `public/`, or update the Dockerfile to build the
Flutter app in a multi-stage image.

Direct preview: `http://localhost:8080/` (or through the gateway at
`http://localhost/` / `http://localhost:18080/`).

## Checks

```bash
cd 01_student_landing_webapp/flutter_app
flutter analyze
flutter test

curl -sS http://localhost/api/courses/ | head -c 500
curl -sS http://localhost/api/auth/health
```

`flutter analyze` should report no errors; the remaining analyzer output is
formatting/deprecation information from the Flutter SDK.

## Status note

`07_premium_credit_dingar` still contains only its Dockerfile/README in this
workspace; there is no runnable balance API. The wallet panel explains ROM
points/premium credits and prompts sign-in rather than calling a live balance.
`02_courses` and PostgreSQL are live and are the catalogue source.
