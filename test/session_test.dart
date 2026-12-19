import 'package:dreg_client/core/account_key.dart';
import 'package:dreg_client/core/api/auth_api.dart';
import 'package:dreg_client/core/db/cache_db.dart';
import 'package:dreg_client/core/db/offline_data.dart';
import 'package:dreg_client/core/net_status.dart';
import 'package:dreg_client/core/preferences.dart';
import 'package:dreg_client/features/dashboard/dashboard_providers.dart';
import 'package:dreg_client/core/api/user_config.dart';
import 'package:dreg_client/core/riverpod.dart';
import 'package:dreg_client/features/auth/accounts.dart';
import 'package:dreg_client/features/auth/session.dart';
import 'package:dreg_client/router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_school.dart';
import 'fixture_loader.dart';
import 'helpers.dart' show memoryCacheDb;

const host = 'https://demo.digitalesregister.it';

void main() {
  late MemorySecretStore secrets;
  late CacheDb db;
  late SharedPreferences prefs;
  late FakeSchool school;
  late ProviderContainer container;

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        fixtureLoaderProvider.overrideWithValue(loadFixture),
        transportFactoryProvider.overrideWithValue((_) => school),
        cacheDbProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      retry: noAutomaticRetry,
    );
    addTearDown(c.dispose);
    return c;
  }

  SessionController controller() => container.read(sessionProvider.notifier);

  setUp(() async {
    secrets = MemorySecretStore();
    db = memoryCacheDb();
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    // A weekday, so the upcoming dashboard is never empty.
    school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    container = make();
  });

  test('sign-in with "stay signed in" saves account and password', () async {
    final r = await controller().signIn(
      host: host,
      username: 'lena',
      password: 'secret',
      remember: true,
    );
    expect(r, isA<LoginSuccess>());
    final session = container.read(sessionProvider)!;
    expect(session.account.displayName, 'Lena Muster');
    expect(container.read(savedAccountsProvider), hasLength(1));
    expect(secrets.values['password.${session.account.id}'], 'secret');
  });

  test('without "stay signed in" the password is not stored', () async {
    await controller().signIn(
      host: host,
      username: 'lena',
      password: 'secret',
      remember: false,
    );
    expect(secrets.values.values, isNot(contains('secret')));
    expect(container.read(savedAccountsProvider), hasLength(1));
  });

  test('failed sign-in changes nothing', () async {
    final r = await controller().signIn(
      host: host,
      username: 'lena',
      password: 'wrong',
      remember: true,
    );
    expect(r, isA<LoginFailed>());
    expect(container.read(sessionProvider), isNull);
    expect(secrets.values, isEmpty);
  });

  test('restore signs in to the last account with a saved password', () async {
    await controller().signIn(
      host: host,
      username: 'lena',
      password: 'secret',
      remember: true,
    );
    container = make(); // "restart the app"
    await container.read(startupProvider.future);
    expect(container.read(sessionProvider)?.account.username, 'lena');
  });

  test('restore without saved password stays signed out, pre-filled', () async {
    await controller().signIn(
      host: host,
      username: 'lena',
      password: 'secret',
      remember: false,
    );
    container = make();
    await container.read(startupProvider.future);
    expect(container.read(sessionProvider), isNull);
    expect(controller().lastAccount?.username, 'lena');
  });

  test('sign-out forgets the account and its password', () async {
    await controller().signIn(
      host: host,
      username: 'lena',
      password: 'secret',
      remember: true,
    );
    await controller().signOut();
    expect(container.read(sessionProvider), isNull);
    expect(container.read(savedAccountsProvider), isEmpty);
    expect(secrets.values.values, isNot(contains('secret')));
  });

  test('switching needs the saved password', () async {
    await controller().signIn(
      host: host,
      username: 'lena',
      password: 'secret',
      remember: false,
    );
    final saved = container.read(savedAccountsProvider).single;
    expect(() => controller().switchTo(saved), throwsA(isA<PasswordNeeded>()));
  });

  test('the demo never touches the secret store', () async {
    await controller().signIn(
      host: 'demo',
      username: '',
      password: '',
      remember: true,
    );
    expect(container.read(sessionProvider)!.isDemo, isTrue);
    await controller().signOut();
    expect(secrets.values, isEmpty);
  });

  group('redirectFor', () {
    Session student() => Session(
      account: const Account(host: host, username: 'lena'),
      config: _config(isStudentOrParent: true),
      transport: FakeSchool(),
    );
    Session teacher() => Session(
      account: const Account(host: host, username: 'anna'),
      config: _config(isStudentOrParent: false),
      transport: FakeSchool(),
    );

    String? go(
      String location, {
      bool starting = false,
      Session? session,
      bool last = false,
      bool adding = false,
    }) => redirectFor(
      location: location,
      starting: starting,
      session: session,
      hasLastAccount: last,
      adding: adding,
    );

    test('splash while starting', () {
      expect(go('/dashboard', starting: true), '/splash');
      expect(go('/splash', starting: true), isNull);
    });

    test('signed out: welcome, or login if an account was used before', () {
      expect(go('/splash'), '/welcome');
      expect(go('/grades'), '/welcome');
      expect(go('/grades', last: true), '/login');
      expect(go('/settings'), isNull);
    });

    test('signed in', () {
      expect(go('/splash', session: student()), '/dashboard');
      expect(go('/login', session: student()), '/dashboard');
      expect(go('/login', session: student(), adding: true), isNull);
      expect(go('/grades', session: student()), isNull);
      expect(go('/unsupported', session: student()), '/dashboard');
    });

    test('teachers see the "not supported yet" page', () {
      expect(go('/dashboard', session: teacher()), '/unsupported');
      expect(go('/unsupported', session: teacher()), isNull);
      expect(go('/settings', session: teacher()), isNull);
    });
  });

  group('offline copy', () {
    Future<void> signInAndLoadDashboard() async {
      await controller().signIn(
        host: host,
        username: 'lena',
        password: 'secret',
        remember: true,
      );
      await container.read(dashboardProvider(true).future);
    }

    test('without internet the app opens with the saved data', () async {
      await signInAndLoadDashboard();
      final shown = container.read(dashboardProvider(true)).requireValue;

      // App restart without internet.
      school.offline = true;
      container = make();
      await controller().restore();
      expect(container.read(sessionProvider)?.account.username, 'lena');
      expect(container.read(authNoticeProvider), isNull);
      expect(container.read(netStatusProvider).offline, isTrue);
      expect(container.read(netStatusProvider).lastOnline, isNotNull);
      final offline = await container.read(dashboardProvider(true).future);
      expect(offline.length, shown.length);
      expect(offline.first.items.first.title, shown.first.items.first.title);

      // Back online: one request, the banner goes away.
      school.offline = false;
      school.requests.clear();
      await container.read(dashboardProvider(true).notifier).refresh();
      expect(school.requests, ['api/student/dashboard/dashboard']);
      expect(container.read(netStatusProvider).offline, isFalse);
    });

    test('without internet and without saved data: sign-in page', () async {
      await controller().signIn(
        host: host,
        username: 'lena',
        password: 'secret',
        remember: true,
      );
      await db.clearAccount(
        accountKey(container.read(sessionProvider)!.account.id),
      );
      school.offline = true;
      container = make();
      await controller().restore();
      expect(container.read(sessionProvider), isNull);
      expect(container.read(authNoticeProvider), AuthNotice.offline);
    });

    test('sign-out deletes the saved data by default', () async {
      await signInAndLoadDashboard();
      final key = accountKey(container.read(sessionProvider)!.account.id);
      expect(await db.lastFetched(key), isNotNull);
      await controller().signOut();
      expect(await db.lastFetched(key), isNull);
    });

    test('… unless switched off', () async {
      await container.read(deleteOnSignOutProvider.notifier).set(false);
      await signInAndLoadDashboard();
      final key = accountKey(container.read(sessionProvider)!.account.id);
      await controller().signOut();
      expect(await db.lastFetched(key), isNotNull);
    });

    test('a saved copy younger than a minute costs no request', () async {
      await signInAndLoadDashboard();
      container = make();
      await controller().restore();
      school.requests.clear();
      await container.read(dashboardProvider(true).future);
      expect(
        school.requests,
        isNot(contains('api/student/dashboard/dashboard')),
      );
    });
  });
}

UserConfig _config({required bool isStudentOrParent}) =>
    UserConfig(userId: 1, fullName: 'X', isStudentOrParent: isStudentOrParent);
