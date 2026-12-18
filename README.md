# dreg-client

Unofficial, open-source client for **Digitales Register**
(e.g. [tfobz.digitalesregister.it](https://tfobz.digitalesregister.it/v2/login)),
for **Windows, Android, Ubuntu/Debian and Fedora**, built with Flutter.

> Status: **in development** (milestone 1 of 5: app shell + demo). The app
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

- Demo mode ("Try the demo"): explore the app with made-up data, no account needed
- Material 3 design, light/dark mode following the system, optional pure black (AMOLED)
- German, Italian and English
- Adaptive layout: bottom bar on phones, side navigation on desktop
- Tells you when a new version is out (can be turned off)

Planned (see the milestones in [`PROMPT.md`](PROMPT.md)):

- Everything the website does (dashboard, homework, grades, calendar, absences,
  messages) for students, parents (multiple accounts/children) and later teachers
- push notifications for new grades, homework, absences, messages
- offline mode with local cache
- grade calculator, charts, "what do I need?" simulator
- Android home-screen widgets, desktop tray

### Privacy

The app only talks to your school's server and, for the update check, to
`api.github.com`. No telemetry, no analytics, no ads.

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

- Code layout: `lib/core/` (API, storage, theme, update check),
  `lib/features/<feature>/` (one folder per screen), `lib/l10n/` (ARB files;
  German `app_de.arb` is the template, add new strings there first).
- Demo/test data: [`test/fixtures/`](test/fixtures/) (synthetic, see its README).
- Server API notes: [`docs/API.md`](docs/API.md).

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
