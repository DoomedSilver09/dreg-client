import 'package:dreg_client/features/auth/account_look.dart';
import 'package:dreg_client/features/auth/accounts.dart';
import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:dreg_client/features/home_widgets/widget_content.dart';
import 'package:dreg_client/features/sync/background_sync.dart';
import 'package:dreg_client/features/sync/sync_settings.dart';
import 'package:dreg_client/features/sync/system_notifications.dart';
import 'package:dreg_client/features/sync/whats_new.dart';
import 'package:dreg_client/l10n/app_localizations_de.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_school.dart';
import 'fakes/fake_sink.dart';

void main() {
  const host = 'https://tfobz.digitalesregister.it';
  final l10n = AppLocalizationsDe();

  setUpAll(() => initializeDateFormatting('de'));

  group('account nickname and colour', () {
    test('survive JSON; old entries without them still load', () {
      const plain = Account(host: host, username: 'lena', displayName: 'Eva');
      final look = plain.withLook(nickname: '  Lena ', color: 3);
      expect(look.nickname, 'Lena');
      expect(look.label, 'Lena');
      expect(Account.fromJson(look.toJson())?.color, 3);
      expect(Account.fromJson(look.toJson())?.nickname, 'Lena');
      expect(Account.fromJson(plain.toJson())?.label, 'Eva');
      expect(plain.toJson().containsKey('nickname'), isFalse);
    });

    test('empty name and unknown colours are cleared', () {
      const a = Account(host: host, username: 'lena');
      expect(a.withLook(nickname: ' ', color: 99).nickname, isNull);
      expect(a.withLook(nickname: null, color: 99).color, isNull);
      expect(a.withLook(nickname: null, color: -1).color, isNull);
      expect(
        Account.fromJson({'host': host, 'username': 'x', 'color': 'red'})
            ?.color,
        isNull,
      );
      expect(accountColors, hasLength(accountColorCount));
    });

    test('copyWith keeps the look', () {
      final a = const Account(
        host: host,
        username: 'lena',
      ).withLook(nickname: 'Lena', color: 1).copyWith(displayName: 'Eva');
      expect((a.nickname, a.color, a.displayName), ('Lena', 1, 'Eva'));
    });

    test('several accounts: the demo does not count', () {
      const a = Account(host: host, username: 'a');
      const b = Account(host: host, username: 'b');
      expect(hasMultipleAccounts([a, Account.demo]), isFalse);
      expect(hasMultipleAccounts([a, b]), isTrue);
    });
  });

  group('naming the account', () {
    const item = NewsItem(
      key: 'm:1',
      kind: NewsKind.message,
      text: 'Neue Mitteilung',
      detail: 'Ausflug',
      route: '/messages',
    );
    const max = (id: 'id|max', label: 'Max');

    test('notification title starts with it, not with hidden details', () {
      expect(
        notificationText(item, l10n, hideDetails: false, account: max).title,
        'Max · Neue Mitteilung',
      );
      expect(
        notificationText(item, l10n, hideDetails: true, account: max).title,
        'Neue Mitteilung',
      );
      expect(
        notificationText(item, l10n, hideDetails: false).title,
        'Neue Mitteilung',
      );
    });

    test('a tap carries the account, keeping other parameters', () {
      expect(notificationRoute('/messages', null), '/messages');
      final uri = Uri.parse(notificationRoute('/grades?semester=2', max));
      expect(uri.path, '/grades');
      expect(uri.queryParameters, {'semester': '2', 'account': 'id|max'});
    });

    test('widget footer', () {
      final content = upcomingContent(
        l10n: l10n,
        days: const <DashboardDay>[],
        now: DateTime(2026, 12, 15, 10),
        updated: DateTime(2026, 12, 15, 10),
        account: 'Max',
      );
      expect(content.footer, 'Max · Stand 10:00');
      final noTime = todayContent(
        l10n: l10n,
        days: const [],
        now: DateTime(2026, 12, 15, 10),
        account: 'Max',
      );
      expect(noTime.footer, 'Max');
    });
  });

  group('background check of all accounts', () {
    final now = DateTime(2026, 12, 15, 10);
    late SharedPreferences prefs;
    late MemorySecretStore secrets;
    late List<FakeSchool> schools;
    late FakeSink sink;
    final extra = <Map<String, Object?>>[];
    final lena = const Account(
      host: host,
      username: 'lena',
      savePassword: true,
    ).withLook(nickname: 'Lena', color: 0);
    final max = const Account(
      host: host,
      username: 'max',
      savePassword: true,
    ).withLook(nickname: 'Max', color: 2);
    // Saved without a password: can't be checked.
    const tom = Account(host: host, username: 'tom');

    Future<void> run() => runBackgroundSync(
      prefs: prefs,
      secrets: secrets,
      transportFor: (_) {
        final school = FakeSchool(clock: () => now)
          ..extraNotifications.addAll(extra);
        schools.add(school);
        return school;
      },
      sink: sink,
      clock: () => now,
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({'settings.language': 'de'});
      prefs = await SharedPreferences.getInstance();
      secrets = MemorySecretStore();
      schools = [];
      sink = FakeSink();
      extra.clear();
      final store = AccountStore(secrets);
      await store.save(lena, password: 'secret');
      await store.save(max, password: 'secret');
      await store.save(tom);
      await store.setActive(lena.id);
    });

    void addMessage() => extra.add({
      'id': 999,
      'title': 'Neue Nachricht',
      'subTitle': 'Ausflug am Freitag',
      'type': 'message',
      'timeSent': '2026-12-15 09:58:00',
    });

    test('each account with a password, named, each signed out', () async {
      await run();
      expect(schools, hasLength(2));
      expect(sink.shown, isEmpty); // first time: baseline

      addMessage();
      await run();
      expect(sink.shown.map((s) => s.title), [
        'Lena · Neue Mitteilung',
        'Max · Neue Mitteilung',
      ]);
      expect(
        sink.shown.map((s) => Uri.parse(s.route).queryParameters['account']),
        [lena.id, max.id],
      );
      for (final school in schools) {
        expect(school.requests, contains('GET logout'));
      }
    });

    test('switched off: only the signed-in account', () async {
      await const SyncSettings(allAccounts: false).save(prefs);
      await run();
      addMessage();
      await run();
      expect(schools, hasLength(2)); // one per run
      expect(sink.shown.map((s) => s.title), ['Lena · Neue Mitteilung']);
    });

    test('no notifications: other accounts are not asked', () async {
      await const SyncSettings(notify: false).save(prefs);
      await run();
      expect(schools, isEmpty); // and no widget placed
    });

    test('which other accounts are checked', () {
      expect(otherAccountsToCheck([lena, max, tom, Account.demo], lena.id), [
        max,
      ]);
    });
  });
}
