# Digitales Register API notes

Unofficial, reverse-engineered. The server can change at any time — parse defensively.

- **Base:** `https://<school>.digitalesregister.it/v2/` (e.g. `tfobz`)
- **Format:** JSON request bodies, `POST` unless noted.
- **Session:** cookies. Clear the cookie jar before each new login.
- **Expired session:** the server answers with HTML containing
  `window.location = ".../v2/login"` instead of JSON → re-login once, retry.
  The old client saw this "unexpected logout" often even with a fresh session
  (parallel requests, clock skew?) and only retried a re-login at most once a
  minute to avoid loops.
- **HTTP redirect variant:** handled the same way if a `3xx` with a `Location`
  containing `/login` ever shows up (the client does not follow redirects).
- **Roles:** unless noted, endpoints are the student/parent views
  (`isStudentOrParent = 1`). Teacher endpoints are not known yet.

Source: behaviour of the unmaintained GPL-3.0 client `miDeb/digitales_register`
(last commit 2024-07), not yet re-verified against the live server.
Mark entries ✅ once you have confirmed them yourself.

Synthetic example responses for every documented endpoint live in
[`test/fixtures/`](../test/fixtures/) (see its README for the mapping).

## Auth

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/auth/login` | `{"username","password"}` (+ `"two_factor"`) | Response: `loggedIn` (bool); on failure `error` = `two_factor_needed` / `two_factor_wrong` / `password_expired`, plus `message`. |
| GET | `/v2/` | – | HTML page; inline JS holds the user config, see below. |
| GET | `logout` | – | Logout. |
| POST | `api/auth/extendSession` | `{"lastAction": <unix seconds>}` | Response: `forceLogout` (bool), `newExpiration` (unix seconds). The old client called it ~25 s before the expected auto-logout. dreg-client calls it within the last minute before expiry, and only if the user tapped or scrolled since the last call (an idle app lets the session expire). |
| POST | `api/auth/setNewPassword` | `{"username","oldPassword","newPassword"}` | Change password (also after `password_expired`). Response has `error`/`message` on failure. Used by the sign-in page and Settings → Account. |
| POST | `/api/auth/resetPassword` (**no** `/v2/`) | `{"email","username"}` | Request reset mail. Response: `message` on success, `error` + `message` on failure. |
| POST | `/api/auth/setNewPassword` (**no** `/v2/`) | `{"username":"","token","email","oldPassword":"","newPassword"}` | Reset with token from mail. Not used by dreg-client: the mail link opens the website. |
| GET | `logout` | – | Ends the session server-side. dreg-client calls it on sign-out and when switching accounts, then drops its cookies. |

Two-factor: a login with `two_factor` that is wrong answers
`error: "two_factor_wrong"`. Silent re-login after an expired session is not
possible for two-factor accounts (it would need a new code); the app then
returns to the sign-in page.

### Inline config in `GET /v2/`

What the old client scraped from the HTML (plain string searches, no DOM):

| Value | How to find it |
|---|---|
| user id | `currentUserId=<int>;` |
| role flag | `var isStudentOrParent=0;` means *not* student/parent (teacher, staff). |
| auto logout | `auto_logout_seconds: <int>,` |
| full name | text after the `>` that closes the element with `navigationProfilePicture`, up to the next `<` |
| picture URL | `src="…"` inside that same element (relative to the host) |
| current semester | the page links to the *other* semester: `semesterWechsel=2` ⇒ semester 1 is active, `semesterWechsel=1` ⇒ semester 2 |

## Dashboard / homework

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/student/dashboard/dashboard` | `{"viewFuture": bool}` | `true` = upcoming, `false` = past. |
| POST | `api/student/dashboard/save_reminder` | `{"date":"yyyy-MM-dd","text"}` | Returns the new item (`type: "homework"`). |
| POST | `api/student/dashboard/delete_reminder` | `{"id"}` | Only for items with `deleteable: true`. |
| POST | `api/student/dashboard/toggle_reminder` | `{"id","type","value"}` | `type` = the item's `type`, `value` = new checked state. Response `{"success": true}`. |

Response of `dashboard`: list of days.

```jsonc
[{ "date": "2026-01-13",
   "items": [{
     "id": 1001,
     "type": "gradeGroup",      // gradeGroup = test/homework set by a teacher
                                // lessonHomework = homework from a lesson
                                // homework = own reminder, grade, observation
     "title": "Schularbeit", "subtitle": "…", "label": "Mathematik",  // label = subject
     "warning": true,           // shown highlighted (tests)
     "checkable": true, "checked": false, "deleteable": false,
     "deadline": "2026-01-13 07:50:00",
     "homework": 0,             // gradeGroup only: 0 = test, >0 = homework kinds
     "grade": "8.50"            // type "grade" only
   }]
}]
```

## Grades

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `?semesterWechsel=<1\|2>` | – | Switch semester before grade calls (server-side state!). Answers with the HTML home page, not JSON. dreg-client serialises the switch with the following grade call so two semesters never interleave. |
| POST | `api/student/all_subjects` | `{"studentId"}` | `studentId` = `currentUserId`. |
| POST | `api/student/subject_detail` | `{"studentId","subjectId"}` | Grades incl. cancelled ones, observations, absences of one subject. |
| POST | `api/student/entry/getGrade` | `{"gradeId"}` | Details of a cancelled grade. Not used by dreg-client yet: `subject_detail` already carries `cancelled`, `cancelledTimeStamp` and `created`. |

- Grades are strings `"7.25"`; South Tyrol notation: `.25` = `+`, `.50` = `½`,
  `.75` = `-` of the next grade (7.75 = "8-").
- `weight` is a percentage (`100`, `50`, `25`).
- `cancelled` is `0`/`1`. Cancelled grades must not count towards averages.
- `averageSemester` / `averageYear` at the top level are strings (`"7.62"` or `"-"`).
- Observations (`typeName` e.g. `Plus`, `Minus`, `Hausaufgabe vergessen`) have no grade.
- `createdTimeStamp` (`"2026-11-16 14:05:00"`) is when the teacher **entered**
  the grade; `date` is the day it counts for. dreg-client shows both
  ("eingetragen …") and uses `createdTimeStamp` for the news page.
  `created` is a ready-made "Lehrer, Datum" string.
  Parsed tolerantly (role: student/parent): `createdTimeStamp`, then
  `createdAt`/`created_at`/`insertTimeStamp`/`enteredAt`, then any other key
  naming a creation/insert time (not `cancelled…`/`updated…`), then a date
  inside `created`. Accepted formats: `yyyy-MM-dd HH:mm:ss`, ISO 8601,
  `dd.MM.yyyy[ HH:mm[:ss]]`, Unix seconds or milliseconds. Observations
  carry the same fields and get the same treatment.
- Dashboard items are checked for the same fields (in case the server adds
  them); if none, the app shows when it first saw them ("Gesehen …").
- Dashboard items (homework, tests, reminders) carry **no** creation time —
  only the due day. dreg-client records when it first saw them instead.
  *Unconfirmed:* the live server may send more fields than the old client
  parsed; a HAR capture of `api/student/dashboard/dashboard` would tell.

## Calendar

| Method | Path | Body |
|---|---|---|
| POST | `api/calendar/student` | `{"startDate":"yyyy-MM-dd"}` (Monday of the week) |

Response: `{ "<yyyy-MM-dd>": { "<?>": { "<?>": { "<hour>": { "isLesson": 1, "lesson": {…} } } } } }`.
The two middle levels have always held a single entry; the old client took
`.values.first.values.first`. Entries with `isLesson: 0` are skipped.

`lesson` fields used: `hour`, `toHour`, `date`, `timeStartObject`/`timeEndObject`
(`{"h":"07","m":"50"}`), `subject.name`, `teachers[]` (`firstName`, `lastName`),
`rooms[].name`, `homeworkExams[]`, `lessonContents[]` (with `submissions[]`),
`linkedHours[]` (double lessons).

Double lessons arrive as **one** entry: `hour` = first, `toHour` = last lesson
number, the lesson's own `timeEndObject` is the end of the *first* hour, and
`linkedHours[]` holds `{hour, timeStartObject, timeEndObject}` for each later
hour (the last one's end time is the real end). `lessonContents[]` items with
`homework` ≠ 0 are homework given in the lesson; `homeworkExams[]` items with
`homework` = 0 are tests.

## Absences

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/student/dashboard/absences` | – | Past absence groups, future (pre-announced) absences, statistics. |

- `absences[]` are *groups* (one per day/reason) with `justified`
  (`1` = not yet justified, `2` = justified, `3` = not justified, `4` = school
  event / for school), `reason`, `reason_signature`, `reason_timestamp`, `note`
  and `group[]` of single hours (`date`, `hour`, `minutes`, `minutes_begin` =
  came late, `minutes_end` = left early). A full hour is `minutes: 50`.
- `futureAbsences[]`: `startDate`, `endDate`, `startTime`/`endTime` (hours),
  `justified`, `reason`, `note`.
- `statistics`: `counter`, `counterForSchool`, `percentage`, `justified`,
  `notJustified`, `delayed`.
- `canEdit`, `selfDeclarationsList[]` (HTML texts of COVID-era
  self-declarations), `isAbsencesSelfDeclarationActive`.
- Justifying an absence from the app: endpoint **unknown**.

## Messages & files

| Method | Path | Body / query | Notes |
|---|---|---|---|
| POST | `api/message/getMyMessages` | `{"filterByLabelName": ""}` | All messages, read and unread (the website sends the empty filter and filters by label itself). |
| POST | `api/message/markAsRead` | `{"messageId"}` | dreg-client calls it when a message is **opened**, like the website (maintainer's decision; the sender may see it). |
| POST | `api/message/archiveMessage` | `{"messageId","archiveType"}` | `archiveType` 1 archives, 2 brings it back. Only offered when `archiveMessageEnabled` > 0. |
| POST | `api/message/reply` | `{"messageId","response":{"response":"<text>"}}` | Answer to a message with `showReply: true`. An answer with a non-empty `error` or `success: false` counts as refused. |
| GET | `api/message/messageSubmissionDownloadEntry` | `?messageId=…&submissionId=…` | Attachment bytes. |
| GET | `api/gradeGroup/gradeGroupSubmissionDownloadEntry` | `?submissionId=…&parentId=…` | Not used yet. |
| GET | `api/lessonContent/lessonContentSubmissionDownloadEntry` | `?parentId=…&submissionId=…` | Not used yet. |

The download endpoints are **GET with query parameters** (that is how the old
client called them; *unconfirmed* on today's server). With an expired
session they answer with the small login-redirect HTML instead of the file;
dreg-client then signs in again once and retries.

Message: `id`, `subject`, `text` (a **Quill delta** as a JSON *string*:
`{"ops":[{"insert":"…"}]}`), `timeSent`, `timeRead` (null = unread),
`fromName`, `recipientString`, `submissions[]`. Attachments are submissions
with `type: "file"` and `isDownloadable: true`; use `id`, `messageId`,
`originalName`, `file`.

Folders and replies (field names from the GPL-3.0 client
Tobias-Bucci/digitales_register, facts only; *unconfirmed* with a capture;
role: student): `label_incoming`, `label_outgoing` (sent by the user: the
"Sent" tab), `label_archived` (also `archived`/`rarchived`: the "Archive"
tab), `archiveMessageEnabled` (> 0: can be archived/brought back),
`showReply` (an answer is possible), `needsResponse`, `response`/`badge`
(the answer given), `historyString` (earlier answers, same text format).
Sometimes a message is wrapped as `{"message": {...}}`. Messages without
any labels count as incoming and not archivable.

Folders as on the website: a message is in "Empfangen" / "Gesendet" /
"Archiviert" / "Alle" unless its `label_incoming` / `label_outgoing` /
`label_archived` / `label_all` is `false` (there is also `label_shared`).
`fromUserId`, `toUserId` (> 0: received), `deleteMessageEnabled` (1 delete,
2 withdraw a sent one).

### Writing (role: student)

Learned from the website's own public script
(`/v2/scripts/main.min.js`, `SendMessageController`; the HTML templates
need a session, so display field names are not confirmed). Not yet
captured from the app.

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/message/getRecipients` | `{"filter"}` | Search, from 2 characters. List of recipient groups; each has `id` and `type` (identity), plus a display name (dreg-client reads `name`, `label`, … defensively). dreg-client waits 400 ms after typing. |
| POST | `api/message/getInitialRecipients` | `{"initialRecipientIds": [<fromUserId>]}` | The sender as a recipient group, for "Reply". |
| POST | `api/message/getRecipientsDetails` | `{"recipientGroups": [<groups as received>]}` | `{recipientsNumber, recipientsDetails: [{…group, details: [{…person, selected, disabled}]}]}`. The website sets every `disabled` to false. |
| POST | `api/message/getTypes` | `{}` | `{types: [{typeId, responseRequired, signatureRequired, …}], permissions: [{id, …}]}`; the first of each is the default ("Keine", "Nur ich" in the website). |
| POST | `api/message/sendMessage` | `{"recipientsDetails": [<as received, selected changed>], "message": {"subject","text","signatureRequired","responseRequired","responseType","permission","submissions"}}` | `text` is a Quill delta as a JSON string. `responseType` = the type's `typeId`, `permission` = the permission's `id`. `submissions`: `{"kind":"forwarded","sourceMessageId","sourceSubmissionId"}` or `{"kind":"temporary","submissionId"}`. Answer `{"success": true}`, else `error` (a message key). |
| POST | `api/message/deleteMessage` | `{"messageId"}` | Delete (received) or withdraw (sent). |
| POST | `api/message/getMessage` | `{"messageId"}` | A sent message: `{message, replies, messageRecipientNames}`. |
| POST | `api/message/getMessageRecipientsOnly` | `{"messageId"}` | `{messageRecipientNames}` for a received one (not used). |

- "Reply" on the website = a **new message** to `fromUserId` with
  subject "RE: …" and the original text quoted (italic) below; "Forward" =
  "WG: …" with the attachments as `forwarded` submissions. `api/message/reply`
  is only the answer to a message that asks for one.
- New attachments: POST `api/message/messageSubmissionUpload` as multipart
  form data, file field `file`, form field `title` (the website also sends
  its `categoryId`, unset for messages; dreg-client leaves it out). Answer:
  `submissionId` (or `entryId`), `originalName`, `title`, `type`; `error` +
  `message` when refused. The message then lists it as
  `{"kind":"temporary","submissionId"}`. (Text and link attachments go
  through `api/message/messageSubmissionCreateTemporaryEntry` `{"entry"}`;
  not used.) dreg-client allows files up to 20 MB.
- dreg-client asks before sending ("Send to n recipients?").

- Delta ops seen/handled: string `insert`s with `bold`, `italic`,
  `underline`, `strike`, `link`; line formats on the `"\n"` insert (`list`:
  `bullet`/`ordered`, `header`). Non-string inserts (images) are skipped.
  Only `http(s)` links are made clickable.
- `originalName` comes from whoever uploaded the file: dreg-client keeps
  letters, digits and `._()[]-` only before using it as a file name.
- Attachments are stored in the app's private cache folder (no storage
  permission) and handed to the viewer via a FileProvider on Android.

## Notifications

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/notification/unread` | – | List: `id`, `title`, `subTitle`, `type`, `objectId`, `timeSent`. |
| POST | `api/notification/markAsRead` | `{"id"}` | Mark one as read. With an empty body `{}` it marks **all** as read. **Not used by dreg-client** (writes to the server; the bell on the website stays as it is). |

- `timeSent` (`"2026-01-11 13:20:00"`) is when the school sent it.
- `type` seen so far: `grade`, `gradeGroup`, `homework`, `lessonHomework`,
  `observation`, `message`; absence notifications contain "absen" in the type.
  Unknown types are shown as generic news.
- dreg-client polls this endpoint (read-only) on every refresh: every 2
  minutes by default while the app is visible, every 15 minutes on desktop
  when hidden or in the Android background task. It then loads the upcoming
  dashboard; `all_subjects` only when the bell has something new or the last
  grade check is 15 minutes old. Errors back off exponentially up to 30 minutes.

## Profile

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/profile/get` | – | `name`, `username`, `email`, `roleName`, `notificationsEnabled` (server e-mails). |
| POST | `api/profile/updateNotificationSettings` | `{"notificationsEnabled": bool}` | Used by the switch on the profile page. Response may carry `error` + `message`. |
| POST | `api/profile/updateProfile` | `{"email","password"}` | Change e-mail (needs the current password). Response: `message`, or `error` + `message`. **Not used**: the app opens the website for this (maintainer's decision). |

## Certificate (Zeugnis)

| Method | Path | Body | Notes |
|---|---|---|---|
| GET | `student/certificate` | – | Returns an **HTML** fragment, not JSON. |

- Role: student (parents presumably the same; unconfirmed). The layout is
  not confirmed yet: dreg-client reads headings (`h1`–`h6`), every table row
  (`tr` → `td`/`th` cells, shown as "first cell … last cell") and the
  remaining paragraphs; anything else is ignored. Loaded only when the page
  is opened, not kept offline. `test/fixtures/certificate.html` is made up.
- Subject colours, short names, focus subjects, the study plan, test
  reminders and exports are computed on the device from the data above;
  nothing about them is sent to the server.

## Class register (Klassenbuch)

| Method | Path | Body | Notes |
|---|---|---|---|
| GET | `register/student?_=<ms>` | – | HTML page; the website opens it before asking for the lessons. dreg-client only sends it, ignores the answer and errors. |
| POST | `api/lesson/student` | – | List of lessons (sometimes wrapped as `{"data": [...]}`). |

- Role: student (parents unconfirmed). Not confirmed with a capture yet;
  the field names come from the GPL-3.0 client
  [Tobias-Bucci/digitales_register](https://github.com/Tobias-Bucci/digitales_register)
  (facts only, no code taken).
- A lesson (sometimes inside `lesson`): `date`, `hour`, `toHour`,
  `timeStart`, `timeEnd`, `subject` (`{id, name}`), `classId` or `class` /
  `schoolClass` (`{id, name}`), `teachers` (list of `{firstName, lastName}`,
  `{name}` or strings), `rooms`, `lessonContents` (`[{name}]`),
  `homeworkExams` (`[{name, homeworkTypeName}]`), `observations`
  (`[{typeName, note}]`), `classComment`, `note`, `description`,
  `lessonTypeName`, `isSubstitute`, `signedByOne`, `hasToBeSigned`,
  `missingStudents`. dreg-client shows date, hours, subject, teachers,
  contents, homework, observations and the comment; unknown fields are
  ignored, lessons without a date dropped.

## Course materials

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/courseContent/getCourse` | `{"classId","subjectId"}` | One course: `id`, `course` (`{id, title}`), `topics` (`[{id, title, number, entries}]`). Subjects without a course answer with an empty body or 403. |

- Role: student. Same source as the class register; unconfirmed.
- The `classId`/`subjectId` pairs come from the class register lessons.
  One request per subject, one after another, only when the page is
  opened. Entries show `title` (or `name`/`fileName`) and `description`;
  only `http(s)` links in `url`/`link`/`href` are opened.
- File entries: `id`, `courseContentId` (else the course's `id`),
  `type` (`file` or `link`), `file` (server key), `originalName`.
- **File download – address not confirmed.** No capture or source shows
  it. dreg-client tries, with GET and the query shown, one after another
  and only when the user taps a file:
  1. `api/courseContent/courseContentDownloadEntry?parentId=<course>&submissionId=<entry>`
     (the pattern of the other `…SubmissionDownloadEntry` downloads)
  2. `api/courseContent/courseContentDownloadEntry?courseContentId=…&entryId=…`
  3. `api/courseContent/downloadEntry?courseContentId=…&entryId=…`
  4. `courseContent/downloadEntry?course=…&entry=…`
  5. `api/courseContent/downloadFile?file=<file>`

  An error status, an HTML page or a JSON `error` counts as "not this
  one"; a network error or lost session stops. The address that worked is
  stored per account (`materials.downloadVia.<account>`) and tried first.
  Files are kept in the private attachments folder. A HAR of one download
  on the website would settle it.

## Offline copy (dreg-client only)

dreg-client keeps the last answer of these read-only requests in a local
SQLite database (drift), per account, so pages appear at once and work
offline: `dashboard/dashboard`, `all_subjects`, `subject_detail` (keyed by
the semester chosen with `?semesterWechsel=`), `calendar/student`,
`dashboard/absences`, `message/getMyMessages`, `notification/unread`,
`profile/get`, plus the parsed `GET /v2/` config. Never sign-in requests,
passwords or writes.

- A saved answer younger than a minute is shown without asking the server.
- After a successful sync, at most every 6 hours, the app also loads
  absences, messages, profile, this and next week's timetable and past
  homework (6 requests, one after the other) so those pages work offline
  even if never opened.

## Request rhythm (dreg-client)

No new endpoints in milestone 4; this is how often the app asks:

- While open: `notification/unread` + `dashboard/dashboard` every 2 minutes
  (5, 15 or off), every 5 minutes when hidden in the desktop tray (e.g.
  after autostart; the maintainer's choice, one light request each time); `all_subjects` only every 15 minutes or when the bell reports news.
  While hidden, nothing is downloaded for offline use.
  Exponential backoff on errors.
- Android background check (WorkManager, at most every 15 minutes, only
  with a network and not while the battery is low; survives restarts): the
  same, only while notifications are on or a home-screen widget is placed;
  `all_subjects` at most hourly per account (the bell still reports new
  grades every check).
- Home-screen widgets: `calendar/student` for this week at most every
  6 hours (plus next week once today's lessons are over and it isn't saved
  yet). The widgets' homework comes from the dashboard request above.
- Grade calculator: no requests; simulated grades are never sent.
- "Check all accounts" (several saved accounts): every other account with a
  saved password gets `auth/login`, the notification/dashboard/grades
  requests above and `logout`, every 15 minutes, one account after the
  other, on its own connection (its own session cookie).

## Still unknown — capture with browser DevTools → Network

How to record and redact a capture: [`CAPTURE.md`](CAPTURE.md).

- Absences: justify / announce from the app (the app shows a hint and
  "Open in browser" instead)
- Messages: display field names of recipients, reply types and replies;
  uploading new attachments
- Course materials: the file download address
- Parent: how one login switches between several children
- Teacher: everything
- Everything above: re-verify against the live server and mark ✅

## Updates (GitHub, not the school server)
- `GET https://api.github.com/repos/<repo>/releases/latest`, at most once
  per start and on "Check now"; can be turned off. Uses `tag_name`,
  `html_url`, `assets[].name`, `assets[].browser_download_url` and
  `assets[].digest` (`"sha256:<hex>"`).
- Android "Update": `GET` the `.apk` asset's `browser_download_url`, only if
  it is `https://github.com/<repo>/releases/download/…` (redirects to
  GitHub's download host). The file must match `digest` when present; it is
  kept in the app's cache (`updates/`, replaced on the next update).

## Computed on the device (no requests)
- Countdown to the next holidays and the end of the semester: from the
  usual South Tyrolean school calendar (Christmas from 24 Dec, carnival the
  week of Shrove Monday, Easter from Holy Thursday, summer from about
  16 June, first semester until 31 January), shown as approximate.
- Report-card average (each subject's average rounded, ½ up), 30-day
  trend, strongest subject, chart of all subjects: from `all_subjects`.
- Tests list: from the upcoming and past dashboard.
- Canteen (Mensa) reminder: a notification on chosen weekdays; no Mensa
  endpoint is used.
- Export (PDF/CSV of grades, absences, tests, homework, this week's
  timetable, messages) and the `.ics` calendar file: from the data above.

