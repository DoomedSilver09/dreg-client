# dreg-client

Unofficial, open-source client for **Digitales Register**
(e.g. [tfobz.digitalesregister.it](https://tfobz.digitalesregister.it/v2/login)),
for **Windows, Android, Ubuntu/Debian and Fedora**, built with Flutter.

> Status: **in development** (milestone 2 of 5: sign-in, dashboard, grades,
> calendar). Not yet tested against the live server: please report problems. The app
> gets built step by step from [`PROMPT.md`](PROMPT.md).
> Not affiliated with the vendor of Digitales Register or any school.

## Download

Go to **Releases** (right side of the repo page) and pick the file for your system:

| System | File |
|---|---|
| Windows | `dreg-client-<version>-setup.exe` (or the portable `.zip`) |
| Android | `dreg-client-<version>.apk` (allow "install unknown apps") |
| Ubuntu / Debian | `dreg-client_<version>-1_amd64.deb` → `sudo apt install ./dreg-client_*.deb` |
| Fedora | `dreg-client-<version>-1.x86_64.rpm` → `sudo dnf install ./dreg-client-*.rpm` |

The app tells you when a new version is out.

## Features

Works today:

- Sign in with your school account (`tfobz` is pre-filled, other schools by
  name), two-factor codes, expired-password change, "forgot password"
- Stay signed in (password stored encrypted on the device) or not, several
  accounts with a quick switcher, silent re-login when the session expires
- Dashboard: upcoming and past homework, tests and reminders; tick items off,
  add and delete your own reminders
- Grades per subject and semester with averages; subject details with
  cancelled grades, observations and absence hours
- Calendar: week timetable, swipe between weeks, lesson details (homework,
  tests, lesson contents); week grid on wide windows
- Teachers get a friendly note and an "Open in browser" button for now
- Demo mode ("Try the demo"): explore the app with made-up data, no account needed
- Material 3 design, light/dark mode following the system, optional pure black (AMOLED)
- German, Italian and English
- Adaptive layout: bottom bar on phones, side navigation on desktop
- Refreshes itself every 2 minutes while open (5, 15 or off in Settings)
- Notifications for new grades, tests, homework, messages and absences, each
  switchable; "hide details" keeps subjects and grades off the lock screen.
  On Android also in the background every 15 minutes (the system's minimum,
  needs "Stay signed in"; not for two-factor accounts)
- "Notifications" page: what's new, with the time a teacher entered a grade or
  the school sent a message. Homework and tests have no time on the server, so
  the app shows when it first saw them
- Absences with statistics, announced absences and their status
- Messages with formatting and attachments (open, save or share); opening a
  message marks it as read, like on the website
- Profile with the school's e-mail notification switch
- Works offline: every page shows the saved copy at once and refreshes in
  the background; without internet the app opens with the saved data and
  shows "Offline · last synced …"
- Grade calculator: weighted averages, a chart of your grades over time,
  simulated grades and "What do I need?" for a target average (simulated
  grades stay on the device and are never sent)
- Android home-screen widgets: "Today" (timetable) and "Upcoming"
  (homework and tests of the next 3 days)
- Two designs: "Jordan" on phones (river, reeds and palms, teal and sand)
  and "Zion" on computers (golden city walls and towers); "Classic" is the
  plain look (Settings → Design). Each comes in light and dark.
- Class register, course materials, countdowns to holidays and the end
  of the semester, estimated report-card average and trend, tests list,
  week view, canteen reminder, app lock (fingerprint/PIN), export of
  everything as PDF/CSV and an .ics file for your calendar app.
- Report card, grades export (PDF, CSV), "Study today" plan, a reminder
  the evening before tests, own subject colours, short names and focus
  subjects, filters on the news page and your own accent colour.
- Every grade, observation and test shows when it was entered
  ("Eingetragen Mo., 2.11., 14:05").
- Windows and Linux: keep running in the tray and start when you sign in,
  both on by default (Settings → Computer); hidden, it only checks for news
  every 15 minutes. On GNOME the tray needs the
  [AppIndicator extension](https://extensions.gnome.org/extension/615/appindicator-support/).
- One-tap updates on Android: "Update" downloads the new version, checks
  it and opens the installer (allow "Install unknown apps" once).
- Several accounts (e.g. one per child): own name and colour per account,
  quick switch from the top bar, notifications for all of them
- Tells you when a new version is out (can be turned off)

Planned (see the milestones in [`PROMPT.md`](PROMPT.md)):

- Switching between children on one parent login, teacher views: waiting
  for network captures of the website, see [`docs/CAPTURE.md`](docs/CAPTURE.md)

### Privacy

The app only talks to your school's server and, for the update check, to
`api.github.com`; when you tap "Update" on Android it downloads the APK from
this repository's GitHub release (`github.com`, which hands it out from
GitHub's download servers). No telemetry, no analytics, no ads. Passwords are kept only
in the system's secure storage (Android Keystore, Windows DPAPI,
Linux Secret Service) and only if you tick "Stay signed in".
To tell what is new, the app remembers IDs and times of entries it has
seen; for the news page it also keeps a list of what was new (subject,
short text, when it was entered and when the app noticed it). Both stay in
the app's private storage and are deleted when you sign out.
For offline use it keeps a copy of your grades, timetable, messages etc. and
downloaded attachments in the app's private folder on the device (never
your password). It is deleted when you sign out (switchable) or with
Settings → Offline data → "Delete saved data now".
The Android widgets show today's lessons and upcoming homework on the home
screen (and so to anyone who sees it); their copy lives in the app's private
storage and is cleared when you sign out. Simulated grades exist only in
memory. With "Check all accounts", the app signs in to your other saved
accounts (only those with "Stay signed in") to look for news, then signs out
again. Nicknames and colours of accounts stay on the device.
Android permissions: notifications; installing updates (only when you tap
"Update"); fingerprint/face for the optional app lock; the calendar only if
you turn on "Add to the phone calendar" (the app writes its own "School"
calendar and reads nothing else). Messages you write go to your school's
server like on the website; the app asks before sending.

## Building the app with AI

1. Open this repo in an AI coding agent (e.g. Claude Code).
2. Paste the part of [`PROMPT.md`](PROMPT.md) below the line.
3. Later: "Continue PROMPT.md with the next milestone."

API knowledge lives in [`docs/API.md`](docs/API.md).

## Developing locally

Install [Flutter](https://docs.flutter.dev/get-started/install), then:

```bash
flutter pub get                    # also generates the translations (lib/l10n/)
flutter run -d linux               # or: -d windows, or an Android device
flutter analyze && flutter test    # what CI runs on every push
```

On Linux, building (and `flutter test`) also needs the GTK 3, X11 and Xi
development files for the tray library, e.g.
`sudo apt-get install libgtk-3-dev libx11-dev libxi-dev` or
`sudo dnf install gtk3-devel libX11-devel libXi-devel`.

- Code layout: `lib/core/` (API, storage, theme, update check),
  `lib/features/<feature>/` (one folder per screen), `lib/l10n/` (ARB files;
  German `app_de.arb` is the template, add new strings there first).
- Demo/test data: [`test/fixtures/`](test/fixtures/) (synthetic, see its README).
- Server API notes: [`docs/API.md`](docs/API.md); recording new ones from
  the website: [`docs/CAPTURE.md`](docs/CAPTURE.md).

Fedora build dependencies: `sudo dnf install clang cmake ninja-build gtk3-devel libsecret-devel`.

## Releasing an update (the easy way)

1. Add a line under `## Unreleased` in `CHANGELOG.md`, commit, push.
2. Run:

   ```bash
   scripts/release.sh 1.2.0
   ```

That bumps the version, tags `v1.2.0` and pushes. GitHub Actions
(`.github/workflows/release.yml`) builds the `.exe`, `.zip`, `.apk`, `.deb`,
`.rpm` and `.tar.gz` and attaches them to a new Release, in about 15 minutes.

- **Test build without releasing:** Actions tab → *Release* → *Run workflow*;
  the files are under the run's *Artifacts*.
- **Every push** runs `flutter analyze` + `flutter test` (`ci.yml`).
- **Dependabot** opens PRs when Actions or Dart packages need updating.

### Android signing (do this once, before the first real release)

Android only installs an update if it's signed with the same key as before.
This is also what makes the in-app "Update" button work: it downloads the new
APK, checks its SHA-256 against the release and opens Android's installer.
If the keys differ, the app says so instead of failing in the installer.

```bash
keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 4096 -validity 10000 -alias dreg
base64 -w0 release.jks
```

In the repo: *Settings → Secrets and variables → Actions*, add
`ANDROID_KEYSTORE_BASE64` (the base64 output), `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS` (`dreg`), `ANDROID_KEY_PASSWORD`. Keep `release.jks` safe and
**never commit it**. Without these secrets the APK is signed with a throwaway debug key.

## License

GPL-3.0. See [LICENSE](LICENSE).
