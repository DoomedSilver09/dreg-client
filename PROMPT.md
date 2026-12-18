# Build prompt — dreg-client

> Paste everything below the line into an AI coding agent (Claude Code, Cursor, …)
> opened **in the root of this repository**. It is written so the agent can work
> in milestones and you can re-run it later ("continue with the next milestone").

---

You are building **dreg-client**, an unofficial, open-source client for
**Digitales Register** (the school register used in South Tyrol), starting with
the school instance `https://tfobz.digitalesregister.it/v2/login`, but the school
host must be configurable (any `https://<school>.digitalesregister.it`).

Work in the repository https://github.com/DoomedSilver09/dreg-client (clone it
first if you are not already inside it).

## 0. Read first

- `README.md` — how the repo, CI and releases work.
- `docs/API.md` — everything known about the server API. **Keep it up to date**:
  whenever you discover or confirm an endpoint, add it there (path, method, body,
  response shape, which role it applies to).
- `.github/workflows/*.yml` and `packaging/` — release builds already exist. Do
  not break them; if you change app id, binary name or dependencies, update them.
- The repository is a Flutter project. The platform folders (`android/`,
  `windows/`, `linux/`) may not exist yet. If they are missing, run
  `flutter create --org it.dreg --project-name dreg_client --platforms=android,windows,linux .`
  first and commit the result. Never overwrite `lib/`, `pubspec.yaml` or `test/`
  when doing so.

## 1. Targets

One Flutter codebase that ships as:

| Platform | Artifact | Built by |
|---|---|---|
| Windows 10/11 x64 | `dreg-client-<ver>-setup.exe` installer + portable `.zip` | `release.yml` |
| Android 8+ | `dreg-client-<ver>.apk` (signed) | `release.yml` |
| Ubuntu / Debian | `dreg-client_<ver>-1_amd64.deb` | `release.yml` (nfpm) |
| Fedora / RHEL | `dreg-client-<ver>-1.x86_64.rpm` | `release.yml` (nfpm) |

Everything must work the same on all four, with platform-specific extras
(widgets on Android, tray on desktop) clearly isolated.

## 2. Tech choices (use these unless there is a strong reason not to)

- Flutter stable (3.47+), Dart 3, Material 3 via the `material_ui` package
  (import `package:material_ui/material_ui.dart`, **not** the deprecated
  `package:flutter/material.dart`), `ThemeMode.system` + manual light/dark toggle.
- State: `flutter_riverpod`. Navigation: `go_router`.
- HTTP: `dio` + `cookie_jar` + `dio_cookie_manager` (the server uses session cookies).
- Secure credentials: `flutter_secure_storage` (libsecret on Linux, DPAPI on Windows, Keystore on Android).
- Offline cache: `drift` (SQLite) — every screen renders from the cache first, then refreshes.
- Background sync + notifications:
  - Android: `workmanager` (periodic task, ≥15 min) + `flutter_local_notifications`.
  - Windows/Linux: while the app runs, a periodic timer; optional "keep running in tray" (`tray_manager` or `system_tray`) with "start on login".
- Android home-screen widget: `home_widget`.
- Charts: `fl_chart`.
- i18n: `flutter_localizations` + `gen-l10n` with ARB files for **German (default), Italian, English**. No hard-coded user-facing strings.
- Lints: `flutter_lints`, `flutter analyze` must be clean; CI runs it.

Folder layout (feature-first):

```
lib/
  main.dart
  app.dart                 # MaterialApp.router, theme, l10n
  core/                    # api client, storage, db, update checker, platform utils
  features/
    auth/  dashboard/  grades/  calendar/  absences/  messages/
    notifications/  calculator/  settings/  profile/
  l10n/                    # app_de.arb, app_it.arb, app_en.arb
```

## 3. API layer

- Base URL: `https://<school>.digitalesregister.it/v2/`. Login:
  `POST api/auth/login` with JSON `{"username","password"}` (+ `"two_factor"`
  when the server answers `error: "two_factor_needed"`). Session lives in cookies.
- After login, `GET /v2/` and parse the inline config from the HTML
  (`currentUserId`, user name, profile picture, `auto_logout_seconds`, role flags).
- Keep the session alive with `POST api/auth/extendSession`; if a response is the
  HTML redirect to `/v2/login`, silently re-login once with stored credentials,
  then retry the request.
- All known endpoints are in `docs/API.md`. Wrap each in a typed method returning
  immutable models (`freezed` or plain classes with `fromJson`). Parse
  defensively: unknown fields ignored, missing fields → null, never crash on
  server changes; log and show "couldn't load" instead.
- Endpoints that are not documented yet (absences, certificate/Zeugnis, profile,
  teacher views): discover them by logging in to the website in a browser,
  opening DevTools → Network, and recording requests. Document them in
  `docs/API.md` before implementing. Ask the maintainer to capture HAR files if
  you cannot log in yourself — never ask for or store their password in the repo.
- Send a clear User-Agent: `dreg-client/<version> (+https://github.com/<owner>/dreg-client)`.
- Be gentle with the server: cache, no request storms, background sync at most
  every 15 minutes, exponential backoff on errors.

## 4. Roles

- **Student** — own dashboard, grades, calendar, absences, messages.
- **Parent** — same views for their child/children. Support **multiple accounts**
  (stored credential sets, quick switcher in the drawer) and, if the server
  exposes a child selector for one parent login, a child switcher. Investigate
  and document how the website switches children.
- **Teacher** — not supported by any existing client. Milestone 5: research the
  teacher API with network captures, then build read-only views first (own
  timetable, classes, class register), write actions later and only with explicit
  confirmation dialogs. If a teacher logs in before this exists, show a friendly
  message plus a button "Open in browser".

## 5. Features

### Parity with the website
Login (school picker with tfobz preset, remember me, 2FA, password change/reset),
dashboard (homework, tests, reminders — create/delete/toggle done), grades per
subject and semester (with grade detail, observations, cancelled grades),
calendar/timetable (week view, swipe between weeks), absences, messages with
attachments (download + open), notifications list, profile.

### Extras (not on the website)
1. **Push notifications** for new grades, new homework/tests, new absences,
   new messages. Per-category toggles. Diff the freshly synced data against the
   cache to decide what is "new". Notifications must not contain more than the
   subject + short text (privacy on the lock screen; toggle to hide details).
2. **Offline mode + cache** — everything viewable offline; show "last synced
   <time>" and an offline banner. Option "delete local data on logout".
3. **Grade calculator** — weighted average per subject (respect the weights the
   server sends), overall average, chart of grades over time, and a "what do I
   need?" simulator: add hypothetical grades and see the new average / the grade
   needed to reach a target. Simulated grades are clearly marked and never synced.
4. **Widgets + dark mode** — Android home-screen widgets: "Today" (timetable)
   and "Upcoming" (homework/tests next 3 days), refreshed by the background task.
   Dark mode follows the system with manual override; optional AMOLED black.
5. **In-app update check** — `lib/core/update_checker.dart` already queries the
   GitHub Releases API. Show a non-blocking banner when a newer version exists,
   with a button to the right asset for the current platform. Setting to turn it
   off. (Android: open the APK URL; desktop: open the release page.)

## 6. Security & privacy

- Credentials only in secure storage, never in logs, SharedPreferences, the
  database or crash reports. Option "don't save password".
- No telemetry, no analytics, no third-party servers. The app only talks to the
  configured school host and `api.github.com` (update check, can be disabled).
- HTTPS only; reject non-`digitalesregister.it` hosts unless the user explicitly
  enters a custom host in an "advanced" field.
- Show a one-time notice: unofficial app, not affiliated with the vendor or school.

## 7. Testing

- A **demo mode** (school "Demo", user "demo") backed by JSON fixtures in
  `test/fixtures/`, so the app and screenshots work without a real account.
- Unit tests for every JSON parser (use the fixtures), the grade calculator and
  the "what is new" diffing. Widget tests for login and dashboard.
- `flutter analyze` and `flutter test` must pass; CI runs both on every push.

## 8. Milestones (do them in order, one PR/commit series each)

1. Platform folders, app shell, theming, l10n, settings, demo mode, update check.
2. Login (+2FA, re-login, multi-account), dashboard, grades, calendar.
3. Offline cache (drift), absences, messages + attachments, profile.
4. Background sync, notifications, Android widgets, desktop tray, grade calculator.
5. Parent child-switching polish, teacher research + read-only views.

After each milestone: update `README.md` (feature list), `docs/API.md`,
`CHANGELOG.md`, bump the version with `scripts/release.sh` **only when the
maintainer asks for a release**.

## 9. Working rules

- Small, focused commits with clear messages. Keep CI green.
- Prefer clear, boring code over cleverness; comment non-obvious server quirks.
- This repo is GPL-3.0. An older unofficial client exists
  (`miDeb/digitales_register`, GPL-3.0, unmaintained since 2024); you may study it
  for API behaviour. If you port code from it, keep its copyright notice in that file.
- When something is ambiguous (UI decisions, new permissions, anything that
  writes data to the server), ask the maintainer instead of guessing.
