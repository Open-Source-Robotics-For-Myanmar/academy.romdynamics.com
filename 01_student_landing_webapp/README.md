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

- Phone: single-column catalogue, bottom-friendly spacing, no top menu,
  stacked course detail.
- Tablet: two-column catalogue/detail layouts, larger touch targets.
- Laptop/desktop: constrained reading width, sticky course-detail fee panel,
  direct hero layout, hover/focus states. The page intentionally has no top
  app bar, drawer, or sidebar navigation; the hero exposes Sign in / Create
  account directly.

The catalogue is loaded from `/api/courses/`; authentication from
`/api/auth/signup`, `/api/auth/signin` and `/api/auth/me`. The API base is
relative, so the app works behind the nginx gateway. A token is persisted with
`shared_preferences` and restored on startup.

Sign-up and sign-in are functional against `03_user_authentication`. After a
successful sign-in the app returns to the catalogue and shows the signed-in
student. Course detail pages show fees, modules and availability; enrollment is
handled by the academy team, so the app starts an enrollment request/contact
flow rather than pretending a payment or seat was booked.

### Responsive architecture

The UI is constraint-driven, not pixel-driven. Four techniques carry most of
the work:

1. **Design system** — `lib/design_system.dart` owns Material 3 color roles,
   text styles, spacing/radius tokens, grid extents and cover-card aspect ratios.
   Screens consume those tokens instead of repeating raw sizes.
2. **Responsive layout** — `LayoutBuilder` measures the parent's available
   width/height (not the window) and chooses layouts; `MediaQuery` is used for
   platform/device-independent window metrics. `GridView` uses `maxExtent` so
   the number of columns changes with the available space, and
   `CourseCover` derives its height from the width at `16:9` with a max height.
3. **Adaptive components** — the catalogue switches from a single column to
   multiple columns, and course detail layouts switch at narrow/tablet/desktop
   breakpoints. There is no top app bar, drawer, or sidebar menu; the hero
   carries the primary Sign in / Create account actions.
4. **Constraint-based layout** — `Expanded`/`Flexible`, `Wrap`, `Center`,
   `AspectRatio`, `ConstrainedBox` and `LayoutBuilder` let children share the
   parent's space. Fixed widths are confined to intentional scaffolds (sidebar,
   drawer, reading column) rather than entire screens.

The catalogue test renders `HomePage` at 390px, 820px and 1440px with an
injectable fake catalogue service and asserts that the API-backed cards render
without layout exceptions. `CourseCover` has a dedicated test at 320/400/480px
to prove its height follows width. Auth and course-detail pages also have
responsive layout tests at the same three widths.

## Build and run

From the repository root:

```bash
cd 01_student_landing_webapp
./build.sh
```

`build.sh` runs `flutter build web --release` and copies `flutter_app/build/web`
into `public/`.cd ../..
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

`flutter analyze` reports no errors or warnings; the remaining lines are
info-level style suggestions from the Flutter SDK.

## Status note

`07_premium_credit_dingar` still contains only its Dockerfile/README in this
workspace; there is no runnable balance API. The wallet panel explains ROM
points/premium credits and prompts sign-in rather than calling a live balance.
`02_courses` and PostgreSQL are live and are the catalogue source.
