import 'dart:convert';
import 'dart:typed_data';

import 'api_transport.dart';
import 'date_shift.dart';
import 'json.dart';

/// Loads a fixture file by name, e.g. `dashboard.json`.
typedef FixtureLoader = Future<String> Function(String name);

/// Demo-mode server: answers requests from the JSON files in `test/fixtures/`.
///
/// The fixtures are written for the reference week starting [referenceMonday].
/// Every date inside them is shifted by whole weeks so that this week becomes
/// the current week (weekdays stay correct).
///
/// Nothing ever leaves the device. Changes (reminders added, ticked or
/// deleted, the selected semester) are kept in memory for this demo session
/// so the app behaves as it would against a real server.
class FixtureTransport implements ApiTransport {
  FixtureTransport(this._load, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final referenceMonday = DateTime.utc(2026, 1, 12);

  final FixtureLoader _load;
  final DateTime Function() _clock;

  int _semester = 1;
  int _nextId = -1;
  final _added = <({String date, Map<String, Object?> item})>[];
  final _deleted = <int>{};
  final _checked = <int, bool>{};

  int get _offsetDays => mondayOf(_clock()).difference(referenceMonday).inDays;

  static const _byPath = {
    'api/auth/login': 'auth_login_ok.json',
    'api/auth/extendSession': 'auth_extend_session.json',
    'api/student/dashboard/absences': 'absences.json',
    'api/message/getMyMessages': 'messages.json',
    'api/notification/unread': 'notifications_unread.json',
    'api/profile/get': 'profile.json',
    'api/lesson/student': 'lesson_student.json',
  };

  /// Endpoints that would change data on the server; they just succeed.
  static const _writes = {
    'api/message/markAsRead',
    'api/message/archiveMessage',
    'api/message/reply',
    'api/message/sendMessage',
    'api/message/deleteMessage',
    'api/notification/markAsRead',
    'api/profile/updateNotificationSettings',
    'api/profile/updateProfile',
    'api/auth/setNewPassword',
    '/api/auth/resetPassword',
  };

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    if (_writes.contains(path)) return {'success': true};

    switch (path) {
      // Writing messages (demo people, made up).
      case 'api/message/getRecipients':
        final q = '${body['filter'] ?? ''}'.toLowerCase();
        return [
          for (final r in _demoRecipients)
            if ('${r['name']}'.toLowerCase().contains(q)) r,
        ];
      case 'api/message/getInitialRecipients':
        return [_demoRecipients.first];
      case 'api/message/getRecipientsDetails':
        final groups = mapsIn(body['recipientGroups']).toList();
        return {
          'recipientsNumber': groups.length,
          'recipientsDetails': [
            for (final g in groups)
              {
                ...g,
                'details': [
                  {'id': g['id'], 'name': g['name'], 'selected': true},
                ],
              },
          ],
        };
      case 'api/message/getTypes':
        return {
          'types': [
            {'typeId': null, 'name': 'Keine', 'responseRequired': false},
            {'typeId': 1, 'name': 'Text', 'responseRequired': true},
          ],
          'permissions': [
            {'id': 1, 'name': 'Nur ich'},
            {'id': 2, 'name': 'Alle Empfänger'},
          ],
        };
      case 'api/message/getMessage':
        return {
          'message': {'id': body['messageId']},
          'messageRecipientNames': ['Rossi Maria (Lehrperson)'],
          'replies': <Object?>[],
        };
      case 'api/courseContent/getCourse':
        // Only Mathematik has a course in the demo; the server answers
        // others with nothing (or 403).
        if (body['subjectId'] != 3) return '';
        return jsonDecode(await _load('course_content.json'));
      case 'api/calendar/student':
        // Show the reference timetable in whatever week was asked for.
        final start = DateTime.tryParse('${body['startDate']}');
        final days = start == null
            ? _offsetDays
            : mondayOf(start).difference(referenceMonday).inDays;
        return shiftDates(await _json('calendar_student.json'), days);

      case 'api/student/subject_detail':
        final id = body['subjectId'];
        try {
          final detail = asMap(
            shiftDates(await _json('subject_detail_$id.json'), _offsetDays),
          )!;
          if (_semester != 1) detail['grades'] = <Object?>[];
          return detail;
        } on Object {
          return {'grades': [], 'observations': [], 'absences': []};
        }

      case 'api/student/all_subjects':
        final all = asMap(
          shiftDates(await _json('all_subjects.json'), _offsetDays),
        )!;
        // (mapsIn returns copies, so build new maps instead of editing.)
        return {
          ...all,
          'subjects': [
            for (final s in mapsIn(all['subjects']))
              {
                ...s,
                'grades': [
                  for (final g in mapsIn(s['grades']))
                    if (asInt(g['semester']) == _semester) g,
                ],
              },
          ],
        };

      case 'api/student/dashboard/dashboard':
        return _dashboard(future: asBool(body['viewFuture']) ?? true);

      case 'api/student/dashboard/save_reminder':
        final item = <String, Object?>{
          'id': _nextId--,
          'type': 'homework',
          'title': '${body['text'] ?? ''}',
          'subtitle': '',
          'label': null,
          'warning': false,
          'checkable': true,
          'checked': false,
          'deleteable': true,
        };
        _added.add((date: '${body['date']}', item: item));
        return item;

      case 'api/student/dashboard/delete_reminder':
        final id = asInt(body['id']);
        if (id != null) _deleted.add(id);
        return {'success': true};

      case 'api/student/dashboard/toggle_reminder':
        final id = asInt(body['id']);
        if (id != null) _checked[id] = asBool(body['value']) ?? false;
        return {'success': true};
    }

    final file = _byPath[path];
    if (file == null) {
      throw ApiException('No demo data for this request', path: path);
    }
    return shiftDates(await _json(file), _offsetDays);
  }

  Future<List<Object?>> _dashboard({required bool future}) async {
    final today = isoDate(_clock());
    final days = <String, List<Object?>>{};
    for (final day in mapsIn(
      shiftDates(await _json('dashboard.json'), _offsetDays),
    )) {
      days['${day['date']}'] = [...asList(day['items'])];
    }
    for (final a in _added) {
      (days[a.date] ??= []).add(a.item);
    }
    final dates =
        days.keys
            .where(
              (d) => future ? d.compareTo(today) >= 0 : d.compareTo(today) < 0,
            )
            .toList()
          ..sort();
    return [
      for (final d in future ? dates : dates.reversed)
        {
          'date': d,
          'items': [
            for (final item
                in days[d]!.map(asMap).whereType<Map<String, Object?>>())
              if (!_deleted.contains(asInt(item['id'])))
                {
                  ...item,
                  if (_checked.containsKey(asInt(item['id'])))
                    'checked': _checked[asInt(item['id'])],
                },
          ],
        },
    ];
  }

  @override
  Future<String> postText(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    final semester = RegExp(r'semesterWechsel=(\d)').firstMatch(path);
    if (semester != null) {
      _semester = int.parse(semester[1]!);
      return '';
    }
    return jsonEncode(await post(path, body));
  }

  @override
  Future<String> getText(String path) async {
    if (path == '' || path == '/') return _load('home.html');
    if (path == 'student/certificate') return _load('certificate.html');
    if (path.startsWith('register/student')) return '';
    if (path == 'logout') return '';
    throw ApiException('No demo data for this page', path: path);
  }

  @override
  Future<Object?> postDirect(String path, Map<String, Object?> body) =>
      post(path, body);

  @override
  Future<String> getTextDirect(String path) => getText(path);

  /// Every demo attachment is the same one-page PDF.
  @override
  Future<Uint8List> download(String path, Map<String, Object?> query) async =>
      Uint8List.fromList(latin1.encode(demoPdf));

  /// Demo: every upload becomes a temporary attachment.
  @override
  Future<Object?> upload(
    String path, {
    required Uint8List bytes,
    required String fileName,
    Map<String, String> fields = const {},
  }) async => {
    'submissionId': 900 + bytes.length % 100,
    'originalName': fileName,
    'title': fields['title'] ?? fileName,
  };

  @override
  void clearSession() {}

  Future<Object?> _json(String name) async => jsonDecode(await _load(name));
}

/// A minimal valid PDF ("Demo") for demo attachments.
final String demoPdf = () {
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    '<< /Length 44 >>\nstream\nBT /F1 24 Tf 72 760 Td (Demo-Anhang) Tj ET\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return out.toString();
}();

const _demoRecipients = <Map<String, Object?>>[
  {'id': 41, 'type': 'teacher', 'name': 'Rossi Maria (Lehrperson)'},
  {'id': 42, 'type': 'teacher', 'name': 'Smith John (Lehrperson)'},
  {'id': 7, 'type': 'class', 'name': '3A Klassenrat'},
  {'id': 77, 'type': 'student', 'name': 'Huber Jonas (3A - Schüler/in)'},
];
