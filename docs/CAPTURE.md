# Recording what the website sends (HAR capture)

dreg-client learns the school server's API from the website itself. Parents
switching between children and every teacher page are still unknown
([`API.md`](API.md#still-unknown--capture-with-browser-devtools--network)).
A **HAR file** records what the browser sends and receives while you click
through the website. It contains your **session**, possibly your
**password**, and the **personal data** shown on the pages (for teachers:
whole classes). Handle it like the register itself.

## 1. Record

1. Open the website (e.g. `https://tfobz.digitalesregister.it`) in Firefox
   or Chrome, **not signed in yet**.
2. Open the developer tools (F12) → **Network**. Tick **Persist logs** /
   **Preserve log**.
3. Sign in and do **only** the steps below, one at a time, slowly.
4. Right-click in the request list → **Save all as HAR** /
   **Save all as HAR with content**.
5. Sign out on the website (ends the recorded session).

**Only look, never save.** Don't press save, send, confirm or delete in a
recording, so nothing changes on the server. Write actions come later and
get their own, separately agreed captures.

### Parent with several children (one login)

1. The start page after signing in.
2. Switch to the other child however the website offers it (menu, picture,
   drop-down), then open Dashboard, Grades and Calendar.
3. Switch back.

### Teacher (read-only)

One recording per area, so files stay small:

1. Start page, own timetable (this week and next).
2. A class: its list, the class register (Klassenbuch) of one day.
3. Grades of one class and subject (just open, don't enter anything).
4. Absences of a class.
5. Anything else you use often. Note in a few words what you clicked.

## 2. Remove secrets and names

From the repository folder:

```bash
dart run scripts/redact_har.dart capture.har capture.redacted.har
```

The script removes cookies, session and CSRF headers, passwords and
two-factor codes, binary files (pictures, PDFs), HTML pages, and replaces
names, user names, e-mail addresses and similar fields with placeholders
(`<lastName 3>`; the same person keeps the same placeholder). It keeps
the structure, ids, grades, dates and texts, which is what's needed to
understand the API.

**Then look through `capture.redacted.har` yourself** (any text editor; search
for your name, your password, a classmate's name). Free text such as lesson
topics or messages may still mention people.

## 3. Share privately

- Never commit `.har` files (the repository ignores them) and never attach
  them to a public issue or pull request.
- Give the redacted file to whoever implements the feature directly, e.g.
  put it into your local checkout and point your AI coding agent at it, or
  send it privately. Delete it when the endpoints are written down in
  [`API.md`](API.md).
- Never share your password; nobody working on dreg-client needs it.
