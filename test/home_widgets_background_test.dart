// Own file (own isolate): nothing here sets up date formatting, like the
// Android background task.
import 'package:dreg_client/features/auth/accounts.dart';
import 'package:dreg_client/features/sync/background_sync.dart';
import 'package:dreg_client/features/sync/sync_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_home_widgets.dart';
import 'fakes/fake_school.dart';
import 'fakes/fake_sink.dart';

void main() {
  const host = 'https://demo.digitalesregister.it';
  final now = DateTime(2026, 12, 15, 10);
  late SharedPreferences prefs;
  late MemorySecretStore secrets;
  late FakeSchool school;
  late FakeSink notifications;
  late FakeHomeWidgets widgets;

  Future<void> run() => runBackgroundSync(
    prefs: prefs,
    secrets: secrets,
    transportFor: (_) => school,
    sink: notifications,
    widgets: widgets,
    clock: () => now,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({'settings.language': 'de'});
    prefs = await SharedPreferences.getInstance();
    secrets = MemorySecretStore();
    school = FakeSchool(clock: () => now);
    notifications = FakeSink();
    widgets = FakeHomeWidgets();
    const account = Account(host: host, username: 'lena', savePassword: true);
    final store = AccountStore(secrets);
    await store.save(account, password: 'secret');
    await store.setActive(account.id);
  });

  test('fills the widgets, also with notifications switched off', () async {
    await const SyncSettings(notify: false).save(prefs);
    await run();
    final shown = widgets.shown.single;
    expect(shown.today.title, 'Heute · 15. Dez.');
    expect(shown.today.rows, isNotEmpty);
    expect(shown.upcoming.title, 'Anstehend');
    expect(school.requests, contains('api/calendar/student'));
    // Grades only matter for notifications.
    expect(school.requests, isNot(contains('api/student/all_subjects')));
    expect(school.requests, contains('GET logout'));
    expect(notifications.shown, isEmpty);
  });

  test('no widget and no notifications: nothing to do', () async {
    await const SyncSettings(notify: false).save(prefs);
    widgets.isPlaced = false;
    await run();
    expect(school.requests, isEmpty);
  });

  test('the timetable is not asked for again within 6 hours', () async {
    await run();
    await run();
    expect(
      school.requests.where((r) => r == 'api/calendar/student'),
      hasLength(1),
    );
    expect(widgets.shown, hasLength(2));
  });
}
