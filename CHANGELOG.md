# Changelog

## Unreleased

## 0.2.1 (2026-12-22)

- News page keeps a history: every new grade, test, homework and
  notification stays listed for about a year (until you sign out), even
  after it is gone from the website's lists. Grades show when the teacher
  entered them and, if later, when the app noticed them; tests and homework
  (the server sends no time for those) show when the app first saw them —
  to 5 minutes on a computer with dreg-client in the tray.

## 0.2.0 (2026-12-22)

### Navigation, overview, messages
- The sidebar shows the main sections (overview, grades, calendar,
  messages, absences, news); everything else is on the new "More" page,
  together with settings, accounts and sign-out. On phones "More" in the
  bottom bar opens that page.
- Overview: every school day until the summer holidays, also days with
  nothing entered (button to show only days with entries); the whole page
  scrolls and the list is built lazily.
- "Grades close" countdown: tap it to set the date your school uses, or go
  back to the end of the semester.
- Messages like on the website: folders Received / Sent / Archived / All,
  search, archive and bring back, delete or withdraw, earlier answers, and
  an answer box for messages that ask for one.
- Write messages: "New message" → search and add recipients → subject,
  text, response options, who sees the replies, pick exactly who gets it →
  send (asks first). "Reply" writes to the sender ("RE: …", original
  quoted), "Forward" passes it on with its attachments. Sent messages show
  their recipients and replies. Attach files from the device ("Add file").
  Endpoints from the website's own script.
- Android: optional "Add to the phone calendar": tests and homework appear
  in the app's own read-only "School" calendar and stay up to date while
  the app refreshes; turning it off deletes that calendar. Asks for the
  calendar permission (`READ_CALENDAR`, `WRITE_CALENDAR`) only then.
- Desktop: hidden in the tray (e.g. after autostart) the app checks every
  5 minutes instead of 15. Android stays at 15 minutes, the system's
  minimum for background work.

### Class register, materials, countdowns, app lock and more
- Class register (More → Class register): lessons with topics, homework,
  observations and comments (`api/lesson/student`).
- Course materials (More → Materials): topics and entries per subject
  (`api/courseContent/getCourse`); links open in the browser, files
  download, open and can be saved or shared (download address not yet
  confirmed: up to five are tried once, the working one is remembered).
- Overview: countdown to the next holidays and the end of the semester
  (approximate South Tyrolean school calendar), with progress.
- Grades: estimated report-card average, 30-day trend, strongest subject
  and a chart of all subjects.
- Absences: pie chart of justified, not justified and school absences.
- Calendar: "Tests" tab (upcoming and past) and a week grid on phones.
- Canteen reminder on chosen weekdays (Settings → Refresh).
- Export page (More → Export data): grades, absences, tests, homework,
  this week's timetable and messages as PDF or CSV, plus an `.ics` file to
  add tests and homework to any calendar app (no permission needed).
- App lock (Settings → Appearance): fingerprint, face or device PIN on
  start and after 30 s in the background; Android and Windows. Uses
  `local_auth` (permission `USE_BIOMETRIC`); Android's main activity is now
  a `FlutterFragmentActivity`.

### Report card, subject looks, study plan, export, reminders
- Report card (More → Report card): `student/certificate` shown as a list.
- Subjects get your own colour, short name and "focus" mark (long-press a
  subject, or the palette button on its page); focus subjects come first.
- "Study today" on the overview: each open test 3 days and 1 day before,
  focus subjects also 5 and 2 days before.
- Grades export as PDF or CSV (Grades → share button).
- Reminder the evening before a test (Settings → Refresh, from 18:00 by
  default, once per test, never counted as news).
- Filters on the news page: grades, homework and tests, messages, absences.
- Accent colour of your choice on top of every design.

### One-tap updates on Android
- "Update" (banner and Settings → Check for updates) downloads the APK from
  the GitHub release inside the app, checks its SHA-256 and opens Android's
  installer. Asks once for "Install unknown apps" (new permission
  `REQUEST_INSTALL_PACKAGES`) and warns when the new APK is signed with
  another key. Desktop still opens the release page.

### New look, entry times, battery-friendly autostart
- Designs "Jordan" (phones: river landscape, teal and sand) and "Zion"
  (computers: golden walls, towers and dome), light and dark, with a
  greeting card on the overview (open items this week, tests). "Classic"
  keeps the old look; Settings → Design.
- When it was entered is shown under every grade, observation and overview
  item ("Eingetragen …"); homework without a server time shows when the app
  first saw it. The entry time is read from more field names and formats.
- Android background check: only with a network and not on low battery;
  all subjects at most hourly. A hint in Settings → Refresh opens the
  system settings when battery optimisation would hold notifications back.
- Windows and Linux: tray and start at sign-in are on by default; while
  hidden the app only checks for news.

### Milestone 5, part 1: several accounts (parents)
- Accounts get an own name and a colour (switcher → pencil), only on this
  device: useful when a parent's accounts for several children all show
  the parent's name. Signing in again keeps them.
- With more than one account, every page's top bar shows whose data it is
  (coloured initial) and switches on tap.
- "Check all accounts" (Settings → Refresh, on by default with several
  accounts): notifications for every account with a saved password, every
  15 minutes, each on its own connection; titles start with the account's
  name (not with "hide details"), and tapping one switches to that account.
  Android's background check does the same.
- Home-screen widgets name the account when several are saved.
- `docs/CAPTURE.md` and `scripts/redact_har.dart`: how to record what the
  website sends (for the teacher views and switching children on one parent
  login) without passwords, session cookies or names.

### Milestone 4: grade calculator, home-screen widgets, desktop tray
- Grade calculator (More → Grade calculator, or the calculator button on a
  subject): weighted averages with the server's weights, a chart of the
  grades and the running average over time, simulated grades (marked,
  dashed in the chart, never sent anywhere, forgotten when the app closes)
  and "What do I need?": the grade needed next to reach a target average.
- Grades overview and subject page show the average with simulated grades
  next to the real one; subject page has a "Grade history" chart.
- Android home-screen widgets "Today" (timetable, tests marked) and
  "Upcoming" (homework and tests of the next 3 school days), refreshed by
  every sync and the background check; tapping opens the calendar or the
  dashboard. The timetable is loaded at most every 6 hours for them. Their
  content is cleared on sign-out.
- The background check also runs for the widgets when notifications are
  off (no grades are loaded then).
- Windows and Linux: Settings → Computer → "Keep running in the tray"
  (closing hides the window, checks every 15 minutes, menu: open, refresh,
  quit) and "Start when you sign in" (starts hidden with the tray).
  Starting the app again brings the running window back.
- Linux packages install the app icon.

### Milestone 3: offline copy, absences, messages, profile
- Offline copy (drift/SQLite): every page shows the saved data at once and
  refreshes in the background; without internet the app opens with it and
  signs in on its own once the server is back. Banner "Offline · last
  synced …" with retry.
- Extra pages (absences, messages, profile, timetable, past homework) are
  saved after a sync at most every 6 hours, so they work offline too.
- Settings → Offline data: delete on sign-out (default on), delete now.
- Absences: statistics, announced absences, groups with status, reason,
  signature, late arrivals / early leaves. Justifying stays on the website.
- Messages: list with unread marks, formatted text (bold, lists, links),
  attachments open in the system viewer and can be saved (desktop:
  Downloads) or shared (Android). Opening a message marks it read.
- Profile: name, user name, e-mail, role, the school's e-mail switch,
  change password; e-mail address changes via the website.
- No new Android permissions (open_filex's storage permissions removed).
- The calendar opens on next week on Saturdays and Sundays.

### Refresh and notifications
- Automatic refresh every 2 minutes while the app is visible (5, 15 or off);
  on desktop every 15 minutes while minimised; exponential backoff on errors.
- System notifications for new grades and observations, tests and homework,
  messages and absences, with per-category switches and "hide details".
  The first check after sign-in is silent, so old entries are never reported.
- Android: optional background check every 15 minutes (WorkManager), only
  with a saved password, not while the app is open, not for two-factor
  accounts; signs out again afterwards.
- Notifications page: timeline of what's new, with the time a grade was
  entered, a notification was sent or (homework/tests) first seen.
- Grade details show when the grade was entered; new dashboard items say
  "new since".
- Badge with the number of unseen entries in the navigation.

### Milestone 2: sign-in, dashboard, grades, calendar
- Sign-in page: school (tfobz pre-filled, demo chip, custom HTTPS host under
  "Advanced"), user name, password, "Stay signed in", two-factor code,
  expired-password change, password reset request.
- Accounts and passwords in secure storage only; several accounts with a
  switcher in the drawer; automatic sign-in at start-up.
- Silent re-login (once, at most once a minute) when the server ends the
  session; keep-alive via `extendSession` while you use the app.
- Teachers see a "not supported yet" page with "Open in browser".
- Dashboard: upcoming/past, tick off, add and delete reminders.
- Grades: semesters, subject averages, subject details with cancelled grades
  and observations, grade detail sheet.
- Calendar: week view with swipe, double lessons, lesson details, week grid on
  wide windows.
- Change password in Settings.
- No automatic retries of failed requests (no request storms); errors show a
  short message with "Try again".
- Demo data: subject details for every subject, double lessons in the
  timetable, more sign-in fixtures (two-factor wrong, password expired,
  teacher, expired session).

### Milestone 1: app shell
- Project skeleton, build prompt, release pipeline for Windows, Android, Ubuntu and Fedora.
- Platform folders for Android, Windows and Linux.
- App shell: adaptive navigation (bottom bar + drawer on phones, permanent
  drawer on wide windows), placeholder pages for all sections.
- Material 3 theme with system/light/dark mode and optional pure-black (AMOLED) dark theme.
- German (default), Italian and English translations; language can be changed in Settings.
- Settings page: appearance, language, update check, about.
- One-time notice that the app is unofficial.
- Demo mode ("Try the demo") backed by the synthetic fixtures in `test/fixtures/`.
- Update banner when a newer GitHub release exists, with "Check now" in Settings.
- `docs/API.md`: absences, notifications, profile and certificate endpoints,
  response shapes, inline config of `GET /v2/`.
