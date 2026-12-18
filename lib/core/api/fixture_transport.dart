import 'dart:convert';

import 'api_transport.dart';
import 'date_shift.dart';

/// Loads a fixture file by name, e.g. `dashboard.json`.
typedef FixtureLoader = Future<String> Function(String name);

/// Demo-mode server: answers requests from the JSON files in `test/fixtures/`.
///
/// The fixtures are written for the reference week starting [referenceMonday].
/// Every date inside them is shifted by whole weeks so that this week becomes
/// the current week (weekdays stay correct). Write requests succeed without
/// doing anything: demo mode never talks to a real server.
class FixtureTransport implements ApiTransport {
  FixtureTransport(this._load, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static final referenceMonday = DateTime.utc(2026, 1, 12);

  final FixtureLoader _load;
  final DateTime Function() _clock;

  int get _offsetDays => mondayOf(_clock()).difference(referenceMonday).inDays;

  static const _byPath = {
    'api/auth/login': 'auth_login_ok.json',
    'api/auth/extendSession': 'auth_extend_session.json',
    'api/student/dashboard/dashboard': 'dashboard.json',
    'api/student/all_subjects': 'all_subjects.json',
    'api/student/dashboard/absences': 'absences.json',
    'api/message/getMyMessages': 'messages.json',
    'api/notification/unread': 'notifications_unread.json',
    'api/profile/get': 'profile.json',
  };

  /// Endpoints that change data on the server. In demo mode they just succeed.
  static const _writes = {
    'api/student/dashboard/save_reminder',
    'api/student/dashboard/delete_reminder',
    'api/student/dashboard/toggle_reminder',
    'api/message/markAsRead',
    'api/notification/markAsRead',
    'api/profile/updateNotificationSettings',
    'api/profile/updateProfile',
  };

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    if (_writes.contains(path)) return {'success': true};

    if (path == 'api/calendar/student') {
      // Show the reference timetable in whatever week was asked for.
      final start = DateTime.tryParse('${body['startDate']}');
      final days = start == null
          ? _offsetDays
          : mondayOf(start).difference(referenceMonday).inDays;
      return shiftDates(await _json('calendar_student.json'), days);
    }

    if (path == 'api/student/subject_detail') {
      final id = body['subjectId'];
      try {
        return shiftDates(await _json('subject_detail_$id.json'), _offsetDays);
      } on Object {
        return {'grades': [], 'observations': [], 'absences': []};
      }
    }

    final file = _byPath[path];
    if (file == null) {
      throw ApiException('No demo data for this request', path: path);
    }
    return shiftDates(await _json(file), _offsetDays);
  }

  @override
  Future<String> getText(String path) async {
    if (path == '' || path == '/') return _load('home.html');
    throw ApiException('No demo data for this page', path: path);
  }

  Future<Object?> _json(String name) async => jsonDecode(await _load(name));
}
