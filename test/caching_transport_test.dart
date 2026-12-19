import 'dart:convert';

import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/core/api/caching_transport.dart';
import 'package:dreg_client/core/db/cache_db.dart';
import 'package:dreg_client/features/grades/grades_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart' show memoryCacheDb;

void main() {
  late CacheDb db;
  late ResponseStore store;
  late FakeSchool school;
  late CachingTransport t;
  final reachable = <bool>[];

  setUp(() {
    db = memoryCacheDb();
    addTearDown(db.close);
    store = ResponseStore(db, 'acc');
    school = FakeSchool();
    reachable.clear();
    t = CachingTransport(
      school,
      store: store,
      onReachable: (ok, _) => reachable.add(ok),
    );
  });

  test('keys ignore body order and include the semester for grades', () {
    expect(
      cachedRequestKey('api/calendar/student', {'b': 1, 'a': 2}, null),
      cachedRequestKey('api/calendar/student', {'a': 2, 'b': 1}, 2),
    );
    expect(
      cachedRequestKey('api/student/all_subjects', {'studentId': 1}, 1),
      isNot(cachedRequestKey('api/student/all_subjects', {'studentId': 1}, 2)),
    );
    expect(cachedRequestKey('api/auth/login', const {}, null), isNull);
    expect(cachedRequestKey('api/message/markAsRead', const {}, null), isNull);
  });

  test('keeps read-only answers, never sign-in or writes', () async {
    await t.postDirect('api/auth/login', {
      'username': 'lena',
      'password': 'secret',
    });
    await t.post('api/message/markAsRead', {'messageId': 1});
    await t.post('api/profile/get');
    final rows = await db.select(db.cachedResponses).get();
    expect(rows.map((r) => r.requestKey), ['api/profile/get {}']);
    expect(rows.map((r) => r.body).join(), isNot(contains('secret')));
  });

  test('the offline copy answers like the server, per semester', () async {
    final online = GradesApi(t, studentId: 1);
    final s1 = await online.overview(1);
    final s2 = await online.overview(2);
    final copy = GradesApi(OfflineCopy(store), studentId: 1);
    expect(
      jsonEncode(
        (await copy.overview(1)).subjects.map((s) => s.grades.length).toList(),
      ),
      jsonEncode(s1.subjects.map((s) => s.grades.length).toList()),
    );
    expect(
      (await copy.overview(2)).subjects.expand((s) => s.grades),
      hasLength(s2.subjects.expand((s) => s.grades).length),
    );
  });

  test('missing entries throw NotCachedException', () async {
    final copy = OfflineCopy(store);
    expect(
      () => copy.post('api/profile/get'),
      throwsA(isA<NotCachedException>()),
    );
    expect(
      () => copy.post('api/auth/login', const {}),
      throwsA(isA<NotCachedException>()),
    );
    await t.post('api/profile/get');
    expect(await copy.post('api/profile/get'), isA<Map<String, Object?>>());
    expect(copy.oldest, isNotNull);
  });

  test('reports whether the server was reachable', () async {
    await t.post('api/profile/get');
    school.offline = true;
    await expectLater(
      t.post('api/profile/get'),
      throwsA(isA<NetworkException>()),
    );
    expect(reachable, [true, false]);
  });
}
