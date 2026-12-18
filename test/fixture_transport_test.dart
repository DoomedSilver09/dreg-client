import 'dart:convert';
import 'dart:io';

import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/core/api/fixture_transport.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

void main() {
  // Thursday in the week starting Monday 2026-12-14: offset = 48 weeks.
  final transport = FixtureTransport(
    loadFixture,
    clock: () => DateTime(2026, 12, 17, 10),
  );

  test('every fixture file is valid JSON', () {
    for (final f in Directory('test/fixtures').listSync().whereType<File>()) {
      if (!f.path.endsWith('.json')) continue;
      expect(
        () => jsonDecode(f.readAsStringSync()),
        returnsNormally,
        reason: f.path,
      );
    }
  });

  test('dashboard dates are moved to the current week', () async {
    final upcoming = await transport.post('api/student/dashboard/dashboard', {
      'viewFuture': true,
    }) as List;
    // Upcoming starts today (Thursday), ascending.
    expect((upcoming.first as Map)['date'], '2026-12-17');
    final past = await transport.post('api/student/dashboard/dashboard', {
      'viewFuture': false,
    }) as List;
    // Past ends yesterday, newest first.
    expect((past.first as Map)['date'], '2026-12-16');
  });

  test('calendar follows the requested week', () async {
    final week = await transport.post('api/calendar/student', {
      'startDate': '2027-01-04',
    }) as Map;
    expect(week.keys, contains('2027-01-04'));
    expect(week.keys, contains('2027-01-08'));
    expect(week.length, 5);
  });

  test('subject detail by id, empty detail for unknown subjects', () async {
    final known = await transport.post('api/student/subject_detail', {
      'studentId': 4711,
      'subjectId': 4,
    }) as Map;
    expect((known['grades'] as List), isNotEmpty);
    final unknown = await transport.post('api/student/subject_detail', {
      'studentId': 4711,
      'subjectId': 12345,
    }) as Map;
    expect(unknown['grades'], isEmpty);
  });

  test('write requests succeed without doing anything', () async {
    expect(
      await transport.post('api/student/dashboard/toggle_reminder', {'id': 1}),
      {'success': true},
    );
  });

  test('home page and unknown requests', () async {
    expect(await transport.getText(''), contains('currentUserId'));
    expect(
      () => transport.post('api/teacher/unknown'),
      throwsA(isA<ApiException>()),
    );
  });

  test('every mapped endpoint has a fixture', () async {
    for (final path in [
      'api/auth/login',
      'api/auth/extendSession',
      'api/student/dashboard/dashboard',
      'api/student/all_subjects',
      'api/student/dashboard/absences',
      'api/message/getMyMessages',
      'api/notification/unread',
      'api/profile/get',
    ]) {
      expect(await transport.post(path), isNotNull, reason: path);
    }
  });
}
