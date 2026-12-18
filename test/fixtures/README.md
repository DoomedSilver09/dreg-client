# Test & demo fixtures

Synthetic server responses used by the unit tests **and** by the in-app demo
mode (school "Demo", user "demo"). Everything here is invented: no real
students, teachers or schools.

- Shapes follow `docs/API.md`. When a live capture shows a different shape,
  update the fixture *and* the parser test together.
- Dates are written relative to the reference week starting **Monday
  2026-01-12**. In demo mode, `FixtureApi` shifts every `yyyy-MM-dd` it finds by
  whole weeks so that the reference week becomes the current week. Grades from
  2025 are shifted too, so they stay "this school year".
- `home.html` mimics the inline config of `GET /v2/`.

| File | Endpoint |
|---|---|
| `auth_login_ok.json`, `auth_login_wrong.json`, `auth_login_two_factor_needed.json`, `auth_login_two_factor_wrong.json`, `auth_login_password_expired.json` | `api/auth/login` |
| `auth_extend_session.json` | `api/auth/extendSession` |
| `home.html` | `GET /v2/` (student) |
| `home_teacher.html` | `GET /v2/` (teacher: `isStudentOrParent=0`) |
| `session_expired.html` | any `/v2/` endpoint after the session ended (JS redirect to `/v2/login`) |
| `dashboard.json` | `api/student/dashboard/dashboard` |
| `all_subjects.json` | `api/student/all_subjects` |
| `subject_detail_<subjectId>.json` | `api/student/subject_detail` |
| `calendar_student.json` | `api/calendar/student` |
| `absences.json` | `api/student/dashboard/absences` |
| `messages.json` | `api/message/getMyMessages` |
| `notifications_unread.json` | `api/notification/unread` |
| `profile.json` | `api/profile/get` |
