# ROM Dynamics Learn — Flutter app

A responsive Flutter Material 3 student landing app for ROM Dynamics Learn.

## Run locally

```bash
flutter pub get
flutter run -d chrome
```

For a production web build:

```bash
flutter build web --release
# or, from the parent 01_student_landing_webapp directory:
# ./build.sh   (runs release build and copies output to public/)
```

The app calls `/api/courses/` and `/api/auth/*` relative to its origin. Run it
behind the repository's nginx gateway (or configure `--dart-define=API_BASE=...`
when serving it from another origin).

## Features

- Course catalogue from PostgreSQL-backed `02_courses`, with search, category
  filters, loading/empty/error states and responsive cards.
- Course detail page with formats/fees, module outline, availability and an
  enrollment/contact flow.
- Sign-up and sign-in screens with form validation, password visibility,
  loading states and server error banners.
- JWT session restore through `/api/auth/me`; sign-out clears the local session.
- Material 3 theme, mobile drawer, tablet two-column layouts and desktop
  constrained layouts.

## Project layout

- `lib/main.dart` — app shell, theme, routes.
- `lib/home_page.dart` — catalogue, navigation, wallet/contact panels.
- `lib/course_detail_page.dart` — course details and enrollment guidance.
- `lib/sign_in_page.dart`, `lib/sign_up_page.dart` — auth forms.
- `lib/auth_controller.dart` — session state and API calls.
- `lib/api_service.dart` — HTTP clients for catalogue/auth.
- `lib/models.dart` — JSON models.
- `lib/widgets.dart` — shared brand, course cover, cards, auth shell.

## Checks

```bash
flutter analyze
flutter test
```

The suite covers the course model, sign-in/sign-up flows, responsive layouts at
390px/820px/1440px, `CourseCover` width-to-height behaviour, and the responsive
catalogue grid. `HomePage` accepts an injectable `coursesService` so these tests
do not need a live backend.
