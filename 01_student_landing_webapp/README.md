# ROM Dynamics Learn — student landing (Phase 6)

Phase 3 turns the landing experience into a responsive Flutter Material 3
application backed by MongoDB. The old hardcoded/static page is replaced by
the Flutter build in `public/`; `02_courses` is the only course data source.

## Architecture

| Piece | Responsibility |
| --- | --- |
| `01_student_landing_webapp` | Flutter web app, nginx static server, health endpoint |
| `02_courses` | FastAPI catalogue; seeds the `courses` collection on startup and reads it |
| `01_mongo_database` | MongoDB with the auth collections and the `courses` collection |
| `03_user_authentication` | Phase 1 sign-up/sign-in, JWT, login history, Telegram notification |
| `00_nginx_proxy` | Public gateway; routes `/api/courses/` and `/api/auth/` to their services |

Each Markdown file in `01_mongo_database/database_design/mongodb_database_design_v1/01_courses/` or `02_diploma_courses/` defines one course. `seed_courses.py` syncs those files into the MongoDB `courses` collection. Accounts, sessions, payments, reviews, wallets and rates live in their own MongoDB collections. Each course has an `outline` with video file names grouped by folder (diploma courses keep module headings). The course detail page renders it as expandable lists. [Phase 6](../PHASE6.md) explains the payment and approval flow.

## Flutter app

`flutter_app/` is a Material 3 app using the Coursera-inspired blue seed
(`#0056D2`) and a light theme. Responsive behaviour:

- On phones and tablets, the top-left menu button opens a drawer. The button
  stays visible while the catalogue scrolls.
- At 1000 logical pixels of usable width with normal text scaling, the menu
  becomes a persistent left sidebar. Enlarging text raises that threshold.
- The fixed top bar shows the signed-in student's PCD balance, profile and notifications.
  Selecting the balance or My Wallet scrolls to wallet activity on the dashboard.
- My Learning shows enrolled courses and payments under review. Both are excluded
  from the catalogue until a payment is rejected.

The catalogue is loaded from `/api/courses/`; authentication from
`/api/auth/signup`, `/api/auth/signin` and `/api/auth/me`. The API base is
relative, so the app works behind the nginx gateway. A token is persisted with
`shared_preferences` and restored on startup.

Sign-in returns students to their selected fee. Payment has no named route or menu item. Open course details and choose a fee to continue. Administrators manage approvals and rates in the admin console.

### Responsive architecture

The UI is constraint-driven, not pixel-driven. Four techniques carry most of
the work:

1. **Design system** — `lib/design_system.dart` owns Material 3 color roles,
   text styles, spacing/radius tokens, grid extents and cover-card aspect ratios.
   Screens consume those tokens instead of repeating raw sizes.
2. **Responsive layout** — `LayoutBuilder` measures the parent's available
   width/height (not the window) and chooses layouts; `MediaQuery` is used for
   text scaling. The catalogue fits one to four columns into the space
   remaining beside the menu. Each row grows with its tallest card.
3. **Adaptive components** — the sidebar and drawer share destinations and
   account actions. Compact screens use a category dropdown and wider screens
   use filter chips.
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

From the repository root, run the following commands.

```bash
cd 01_student_landing_webapp/flutter_app
flutter test
cd ..
./build.sh
cd ..
./deploy.sh
```

Use the gateway at `http://localhost/` in staging. The student container serves the generated Flutter files from `public/` on the internal network.
