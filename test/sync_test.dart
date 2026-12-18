import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/features/auth/accounts.dart';
import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:dreg_client/features/grades/grade_models.dart';
import 'package:dreg_client/features/notifications/server_notifications.dart';
import 'package:dreg_client/features/sync/background_sync.dart';
import 'package:dreg_client/features/sync/seen_store.dart';
import 'package:dreg_client/features/sync/sync_controller.dart';
import 'package:dreg_client/features/sync/sync_engine.dart';
import 'package:dreg_client/features/sync/sync_settings.dart';
import 'package:dreg_client/features/sync/system_notifications.dart';
import 'package:dreg_client/features/sync/whats_new.dart';
import 'package:dreg_client/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Locale;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_school.dart';
import 'fakes/fake_sink.dart';

const host = 'https://demo.digitalesregister.it';
final now = DateTime(2026, 12, 15, 10);

DashboardDay day(List<DashboardItem> items) =>
    DashboardDay(date: DateTime(2026, 12, 16), items: items);

DashboardItem exam(int id) => DashboardItem(
  id: id,
  type: DashboardItemType.gradeGroup,
  title: 'Schularbeit',
  subject: 'Mathematik',
  homeworkKind: 0,
);

GradesOverview grades(List<Grade> g) => GradesOverview(
  subjects: [SubjectGrades(id: 4, name: 'Mathematik', grades: g)],
);

Grade grade(String raw, DateTime created) => Grade(
  raw: raw,
  value: double.parse(raw),
  weight: 100,
  type: 'Schularbeit',
  createdAt: created,
);

void main() {
  late SharedPreferences prefs;
  late SeenStore seen;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    seen = SeenStore(prefs, '$host|lena');
  });

  group('what is new', () {
    test(
      'first sync is a silent baseline, then only new items count',
      () async {
        var upcoming = [
          day([exam(1)]),
        ];
        final sources = SyncSources(
          notifications: () async => const [],
          upcoming: () async => upcoming,
          grades: () async => grades([]),
        );
        var out = await runSync(
          sources: sources,
          seen: seen,
          gradesDue: true,
          now: now,
        );
        expect(out.fresh, isEmpty);

        upcoming = [
          day([exam(1), exam(2)]),
        ];
        out = await runSync(
          sources: sources,
          seen: seen,
          gradesDue: true,
          now: now.add(const Duration(minutes: 2)),
        );
        expect(out.fresh.map((i) => i.key), ['d:gradeGroup:2']);
        expect(out.fresh.single.kind, NewsKind.test);
        expect(
          seen.firstSeen()['d:gradeGroup:2'],
          now.add(const Duration(minutes: 2)),
        );
        expect(seen.firstSeen()['d:gradeGroup:1'], isNull); // baseline
      },
    );

    test('a source that failed at the baseline is baselined later', () async {
      var gradesOk = false;
      final g = grades([grade('7.5', DateTime(2026, 12, 1, 14, 5))]);
      final sources = SyncSources(
        notifications: () async => const [],
        upcoming: () async => const [],
        grades: () async =>
            gradesOk ? g : throw const NetworkException('offline'),
      );
      await runSync(sources: sources, seen: seen, gradesDue: true, now: now);
      gradesOk = true;
      final out = await runSync(
        sources: sources,
        seen: seen,
        gradesDue: true,
        now: now,
      );
      expect(out.fresh, isEmpty, reason: 'old grades are not news');
    });

    test(
      'grades are fetched only when due or when the bell has news',
      () async {
        var gradeCalls = 0;
        var bell = <ServerNotification>[];
        final sources = SyncSources(
          notifications: () async => bell,
          upcoming: () async => const [],
          grades: () async {
            gradeCalls++;
            return grades([]);
          },
        );
        await runSync(sources: sources, seen: seen, gradesDue: true, now: now);
        expect(gradeCalls, 1);
        await runSync(sources: sources, seen: seen, gradesDue: false, now: now);
        expect(gradeCalls, 1);
        bell = [const ServerNotification(id: 9, title: 'x', type: 'grade')];
        await runSync(sources: sources, seen: seen, gradesDue: false, now: now);
        expect(gradeCalls, 2);
      },
    );

    test('reports an error only when nothing could be loaded', () async {
      Future<Never> fail() async => throw const NetworkException('offline');
      final out = await runSync(
        sources: SyncSources(notifications: fail, upcoming: fail, grades: fail),
        seen: seen,
        gradesDue: true,
        now: now,
      );
      expect(out.failed, isTrue);
    });

    test('a new grade carries the time it was entered', () async {
      final entered = DateTime(2026, 12, 15, 9, 41);
      final items = newsFrom(grades: grades([grade('7.75', entered)]));
      expect(items.single.enteredAt, entered);
      expect(items.single.text, 'Schularbeit: 8-');
      expect(items.single.subject, 'Mathematik');
    });

    test('own reminders and grade copies on the dashboard are not news', () {
      final items = newsFrom(
        upcoming: [
          day([
            const DashboardItem(
              id: 5,
              type: DashboardItemType.reminder,
              title: 'mine',
            ),
            const DashboardItem(
              id: 6,
              type: DashboardItemType.grade,
              title: 'grade',
            ),
          ]),
        ],
        notifications: const [
          ServerNotification(id: 1, title: 'Neue Bewertung', type: 'grade'),
          ServerNotification(id: 2, title: 'Neue Nachricht', type: 'message'),
        ],
      );
      expect(items.map((i) => i.key), ['n:2']);
      expect(items.single.route, '/messages');
    });

    test('remembers keys only, no content', () async {
      final sources = SyncSources(
        notifications: () async => const [],
        upcoming: () async => [
          day([exam(1)]),
        ],
        grades: () async => grades([grade('7.5', now)]),
      );
      await runSync(sources: sources, seen: seen, gradesDue: true, now: now);
      final stored = prefs.getKeys().map((k) => '$k=${prefs.get(k)}').join(' ');
      expect(stored, isNot(contains('Mathematik')));
      expect(stored, isNot(contains('Schularbeit')));
      expect(stored, isNot(contains('lena')));
    });
  });

  group('refresh timing', () {
    test('chosen interval while visible, off when 0', () {
      expect(
        nextDelay(
          refreshMinutes: 2,
          visible: true,
          desktop: false,
          failures: 0,
        ),
        const Duration(minutes: 2),
      );
      expect(
        nextDelay(refreshMinutes: 0, visible: true, desktop: true, failures: 0),
        isNull,
      );
    });

    test('hidden: 15 minutes on desktop, background task on Android', () {
      expect(
        nextDelay(
          refreshMinutes: 2,
          visible: false,
          desktop: true,
          failures: 0,
        ),
        const Duration(minutes: 15),
      );
      expect(
        nextDelay(
          refreshMinutes: 2,
          visible: false,
          desktop: false,
          failures: 0,
        ),
        isNull,
      );
    });

    test('exponential backoff capped at 30 minutes', () {
      Duration? d(int f) => nextDelay(
        refreshMinutes: 2,
        visible: true,
        desktop: false,
        failures: f,
      );
      expect(d(1), const Duration(minutes: 4));
      expect(d(2), const Duration(minutes: 8));
      expect(d(3), const Duration(minutes: 16));
      expect(d(4), const Duration(minutes: 30));
      expect(d(20), const Duration(minutes: 30));
    });
  });

  group('notification text', () {
    final l10n = lookupAppLocalizations(const Locale('de'));
    final item = newsFrom(grades: grades([grade('7.5', now)])).single;

    test('subject and short text', () {
      final t = notificationText(item, l10n, hideDetails: false);
      expect(t.title, 'Neue Note in Mathematik');
      expect(t.body, 'Schularbeit: 7½');
    });

    test('hidden details show only the kind', () {
      final t = notificationText(item, l10n, hideDetails: true);
      expect(t.title, 'Neue Note');
      expect(t.body, isNull);
    });

    test('long texts are cut', () {
      final long = NewsItem(
        key: 'n:1',
        kind: NewsKind.message,
        text: 'Neue Nachricht',
        detail: 'x' * 300,
        route: '/messages',
      );
      expect(notificationText(long, l10n, hideDetails: false).body!.length, 80);
    });
  });

  group('background task', () {
    late MemorySecretStore secrets;
    late FakeSchool school;
    late FakeSink sink;

    Future<void> run() => runBackgroundSync(
      prefs: prefs,
      secrets: secrets,
      transportFor: (_) => school,
      sink: sink,
      clock: () => now,
    );

    setUp(() async {
      secrets = MemorySecretStore();
      school = FakeSchool(clock: () => now);
      sink = FakeSink();
      await prefs.setString('settings.language', 'de');
      const account = Account(host: host, username: 'lena', savePassword: true);
      final store = AccountStore(secrets);
      await store.save(account, password: 'secret');
      await store.setActive(account.id);
    });

    test('baseline first, then notifies new entries and signs out', () async {
      await run();
      expect(sink.shown, isEmpty);
      expect(school.requests, contains('GET logout'));

      school.extraUpcoming['2026-12-17'] = [
        {
          'id': 777,
          'type': 'gradeGroup',
          'title': 'Test',
          'subtitle': 'Vektoren',
          'label': 'Mathematik',
          'homework': 0,
          'checkable': true,
        },
      ];
      school.extraNotifications.add({
        'id': 999,
        'title': 'Neue Nachricht',
        'subTitle': 'Ausflug am Freitag',
        'type': 'message',
        'timeSent': '2026-12-15 09:58:00',
      });
      await run();
      expect(sink.shown.map((s) => s.title), [
        'Neue Prüfung in Mathematik',
        'Neue Mitteilung',
      ]);
      expect(sink.shown.last.body, 'Ausflug am Freitag');
    });

    test('respects the category switches', () async {
      await run();
      await const SyncSettings(homework: false).save(prefs);
      school.extraUpcoming['2026-12-17'] = [
        {'id': 777, 'type': 'gradeGroup', 'title': 'Test', 'homework': 0},
      ];
      await run();
      expect(sink.shown, isEmpty);
    });

    test('does nothing while the app itself is open', () async {
      await prefs.setInt(
        foregroundSyncKey,
        now.subtract(const Duration(minutes: 1)).millisecondsSinceEpoch,
      );
      await run();
      expect(school.requests, isEmpty);
    });

    test('does nothing without a saved password', () async {
      secrets = MemorySecretStore();
      await run();
      expect(school.requests, isEmpty);
    });

    test('two-factor accounts cannot sign in in the background', () async {
      secrets = MemorySecretStore();
      const account = Account(host: host, username: 'tfa', savePassword: true);
      final store = AccountStore(secrets);
      await store.save(account, password: 'secret');
      await store.setActive(account.id);
      await run();
      expect(school.requests, ['api/auth/login']);
    });

    test('switched off', () async {
      await const SyncSettings(background: false).save(prefs);
      await run();
      expect(school.requests, isEmpty);
    });
  });
}
