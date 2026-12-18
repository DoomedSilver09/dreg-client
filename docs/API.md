# Digitales Register API notes

Unofficial, reverse-engineered. The server can change at any time — parse defensively.

- **Base:** `https://<school>.digitalesregister.it/v2/` (e.g. `tfobz`)
- **Format:** JSON request bodies, `POST` unless noted.
- **Session:** cookies. Clear the cookie jar before each new login.
- **Expired session:** the server answers with HTML containing
  `window.location = ".../v2/login"` instead of JSON → re-login once, retry.

Source: behaviour of the unmaintained GPL-3.0 client `miDeb/digitales_register`
(last commit 2024-07), not yet re-verified against the live server.
Mark entries ✅ once you have confirmed them yourself.

## Auth

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `api/auth/login` | `{"username","password"}` (+ `"two_factor"`) | Response: `loggedIn` (bool); on failure `error` = `two_factor_needed` / `two_factor_wrong` / `password_expired`, plus `message`. |
| GET | `/v2/` | – | HTML page; inline JS holds `currentUserId`, `navigationProfilePicture`, `auto_logout_seconds`, `isStudentOrParent`. |
| GET | `logout` | – | Logout. |
| POST | `api/auth/extendSession` | `{"lastAction": <unix seconds>}` | Response: `forceLogout`, `newExpiration`. |
| POST | `api/auth/setNewPassword` | `{"username","oldPassword","newPassword"}` | Change (expired) password. |
| POST | `/api/auth/resetPassword` (**no** `/v2/`) | `{"email","username"}` | Request reset mail. |
| POST | `/api/auth/setNewPassword` (**no** `/v2/`) | `{"username":"","token","email","oldPassword":"","newPassword"}` | Reset with token from mail. |

## Dashboard / homework

| Method | Path | Body |
|---|---|---|
| POST | `api/student/dashboard/dashboard` | `{"viewFuture": bool}` |
| POST | `api/student/dashboard/save_reminder` | `{"date":"yyyy-MM-dd","text"}` |
| POST | `api/student/dashboard/delete_reminder` | `{"id"}` |
| POST | `api/student/dashboard/toggle_reminder` | `{"id","type","value"}` |

## Grades

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | `?semesterWechsel=<1\|2>` | – | Switch semester before grade calls. |
| POST | `api/student/all_subjects` | `{"studentId"}` | `studentId` = `currentUserId`. |
| POST | `api/student/subject_detail` | `{"studentId","subjectId"}` | |
| POST | `api/student/entry/getGrade` | `{"gradeId"}` | Details of a cancelled grade. |

## Calendar

| Method | Path | Body |
|---|---|---|
| POST | `api/calendar/student` | `{"startDate":"yyyy-MM-dd"}` (Monday of the week) |

## Messages & files

| Method | Path | Body |
|---|---|---|
| POST | `api/message/getMyMessages` | – |
| POST | `api/message/markAsRead` | `{"messageId"}` |
| POST | `api/message/messageSubmissionDownloadEntry` | `{"messageId","submissionId"}` |
| POST | `api/gradeGroup/gradeGroupSubmissionDownloadEntry` | `{"submissionId","parentId"}` |
| POST | `api/lessonContent/lessonContentSubmissionDownloadEntry` | `{"parentId","submissionId"}` |

## Still unknown — capture with browser DevTools → Network

- Absences (list, justify)
- Notifications (list, mark read)
- Certificate / Zeugnis
- Profile (email, notification settings, picture)
- Parent: how one login switches between several children
- Teacher: everything
