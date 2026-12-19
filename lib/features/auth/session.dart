import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/account_key.dart';
import '../../core/api/api_transport.dart';
import '../../core/api/caching_transport.dart';
import '../../core/api/auth_api.dart';
import '../../core/api/fixture_transport.dart';
import '../../core/api/http_transport.dart';
import '../../core/api/user_config.dart';
import '../../core/db/cache_db.dart';
import '../../core/db/offline_data.dart';
import '../../core/net_status.dart';
import '../../core/school_host.dart';
import '../../core/preferences.dart';
import '../sync/seen_store.dart';
import 'accounts.dart';

export 'accounts.dart' show Account;

/// A signed-in account together with what the server told us about the user.
class Session {
  const Session({
    required this.account,
    required this.config,
    required this.transport,
    this.cache,
  });

  final Account account;
  final UserConfig config;

  /// How requests for this session reach the server (or the demo fixtures).
  final ApiTransport transport;

  /// The offline copy of this account (null in demo mode).
  final ResponseStore? cache;

  /// Answers requests from the offline copy only (null in demo mode).
  OfflineCopy? offlineCopy() => cache == null ? null : OfflineCopy(cache!);

  bool get isDemo => account.isDemo;

  /// Teachers and staff: not supported yet (milestone 5).
  bool get isTeacher => !config.isStudentOrParent;

  AuthApi get auth => AuthApi(transport, origin: account.host);
}

/// Why the user is looking at the sign-in page instead of their data.
enum AuthNotice { sessionExpired, autoLoginFailed, offline }

/// Loads a demo fixture from the app bundle. Tests override this.
final fixtureLoaderProvider = Provider<FixtureLoader>(
  (ref) =>
      (name) => rootBundle.loadString('test/fixtures/$name'),
);

/// Creates the transport for a school. Tests override this with fakes.
final transportFactoryProvider = Provider<ApiTransport Function(String host)>((
  ref,
) {
  final loader = ref.watch(fixtureLoaderProvider);
  return (host) =>
      SchoolHost.isDemo(host) ? FixtureTransport(loader) : HttpTransport(host);
});

final secretStoreProvider = Provider<SecretStore>((ref) => SecureSecretStore());

final accountStoreProvider = Provider<AccountStore>(
  (ref) => AccountStore(ref.watch(secretStoreProvider)),
);

/// Saved accounts, for the switcher. Kept in sync by [SessionController].
class SavedAccounts extends Notifier<List<Account>> {
  @override
  List<Account> build() => const [];

  void set(List<Account> accounts) => state = accounts;
}

final savedAccountsProvider = NotifierProvider<SavedAccounts, List<Account>>(
  SavedAccounts.new,
);

/// Message for the sign-in page, cleared once shown.
class AuthNoticeController extends Notifier<AuthNotice?> {
  @override
  AuthNotice? build() => null;

  void set(AuthNotice? notice) => state = notice;
}

final authNoticeProvider = NotifierProvider<AuthNoticeController, AuthNotice?>(
  AuthNoticeController.new,
);

/// Thrown by [SessionController.switchTo] when the account has no saved
/// password; the UI then opens the sign-in page for it.
class PasswordNeeded implements Exception {
  const PasswordNeeded(this.account);
  final Account account;
}

/// The current session, or null when nobody is signed in.
class SessionController extends Notifier<Session?> {
  SessionKeeper? _keeper;
  String? _password;

  @override
  Session? build() {
    ref.onDispose(() => _keeper?.stop());
    return null;
  }

  AccountStore get _store => ref.read(accountStoreProvider);

  /// The account that was last used, for pre-filling the sign-in page.
  Account? lastAccount;

  /// At app start: load saved accounts and sign in to the last one if its
  /// password is saved. Never throws.
  Future<void> restore() async {
    try {
      final accounts = await _store.load();
      ref.read(savedAccountsProvider.notifier).set(accounts);
      final activeId = await _store.activeId();
      final active = accounts.where((a) => a.id == activeId).firstOrNull;
      lastAccount = active;
      if (active == null) return;
      final password = await _store.password(active);
      if (password == null) return;
      final result = await signIn(
        host: active.host,
        username: active.username,
        password: password,
        remember: true,
      ).timeout(const Duration(seconds: 25));
      if (result is! LoginSuccess) {
        ref.read(authNoticeProvider.notifier).set(AuthNotice.autoLoginFailed);
      }
    } on Object catch (e) {
      if (e is NetworkException || e is TimeoutException) {
        // No internet: open the app with the offline copy if there is one.
        final active = lastAccount;
        String? password;
        try {
          password = active == null ? null : await _store.password(active);
        } on Object {
          password = null;
        }
        if (active != null &&
            password != null &&
            await _startOffline(active, password)) {
          return;
        }
        ref.read(authNoticeProvider.notifier).set(AuthNotice.offline);
        return;
      }
      debugPrint('dreg: restoring the session failed: ${e.runtimeType}');
      ref.read(authNoticeProvider.notifier).set(AuthNotice.autoLoginFailed);
    }
  }

  /// Signs in. On [LoginSuccess] the new session replaces the current one
  /// and the account is saved (with the password only if [remember]).
  /// Other results are returned for the sign-in page to handle (2FA, …).
  Future<LoginResult> signIn({
    required String host,
    required String username,
    required String password,
    required bool remember,
    String? twoFactorCode,
  }) async {
    if (SchoolHost.isDemo(host)) {
      await startDemo();
      return LoginSuccess(state!.config);
    }

    final transport = ref.read(transportFactoryProvider)(host);
    final auth = AuthApi(transport, origin: host);
    final result = await auth.login(
      username,
      password,
      twoFactorCode: twoFactorCode,
    );
    if (result is! LoginSuccess) return result;

    final before = (await _store.load()).where(
      (a) => a.id == Account(host: host, username: username).id,
    );
    var account =
        Account(
          host: host,
          username: username,
          displayName: result.config.fullName,
          savePassword: remember,
        ).withLook(
          nickname: before.firstOrNull?.nickname,
          color: before.firstOrNull?.color,
        );
    final saved = await _store.save(account, password: password);
    await _store.setActive(account.id);
    ref.read(savedAccountsProvider.notifier).set(saved);
    account = saved.firstWhere((a) => a.id == account.id);

    // Kept in memory only (unless "remember" saved it to secure storage), for
    // silent re-login when the server drops the session. Two-factor accounts
    // cannot re-login without a new code; they are sent to the sign-in page.
    _password = password;
    _setUpRelogin(transport, auth, username);
    final cache = _cacheFor(account);
    await _saveConfig(cache, result.config);
    _replace(
      Session(
        account: account,
        config: result.config,
        transport: _cached(transport, cache),
        cache: cache,
      ),
    );
    return result;
  }

  void _setUpRelogin(ApiTransport transport, AuthApi auth, String username) {
    if (transport is HttpTransport) {
      transport.relogin = () async =>
          (await auth.login(username, _password ?? '')) is LoginSuccess;
      transport.onSessionLost = _sessionLost;
    }
  }

  ResponseStore? _cacheFor(Account account) {
    if (account.isDemo) return null;
    final db = ref.read(cacheDbProvider);
    return db == null ? null : ResponseStore(db, accountKey(account.id));
  }

  ApiTransport _cached(ApiTransport transport, ResponseStore? cache) =>
      cache == null
      ? transport
      : CachingTransport(
          transport,
          store: cache,
          onReachable: ref.read(netStatusProvider.notifier).reachable,
        );

  static const _configKey = 'config';

  Future<void> _saveConfig(ResponseStore? cache, UserConfig config) async {
    try {
      await cache?.write(
        _configKey,
        jsonEncode(config.toJson()),
        DateTime.now(),
      );
    } on Object catch (e) {
      debugPrint('dreg: could not save the config: ${e.runtimeType}');
    }
  }

  /// Opens [account] without the server, from its offline copy. Requests
  /// sign in on their own once the server is reachable again.
  Future<bool> _startOffline(Account account, String password) async {
    final cache = _cacheFor(account);
    if (cache == null) return false;
    try {
      final row = await cache.read(_configKey);
      final config = row == null
          ? null
          : UserConfig.fromJson(jsonDecode(row.body));
      if (config == null) return false;
      final transport = ref.read(transportFactoryProvider)(account.host);
      _password = password;
      _setUpRelogin(
        transport,
        AuthApi(transport, origin: account.host),
        account.username,
      );
      _replace(
        Session(
          account: account,
          config: config,
          transport: _cached(transport, cache),
          cache: cache,
        ),
      );
      ref
          .read(netStatusProvider.notifier)
          .reset(
            offline: true,
            lastOnline: await cache.db.lastFetched(cache.account),
          );
      return true;
    } on Object catch (e) {
      debugPrint('dreg: offline start failed: ${e.runtimeType}');
      return false;
    }
  }

  /// Signs in to the built-in demo school (no network access at all).
  Future<void> startDemo() async {
    final transport = ref.read(transportFactoryProvider)(SchoolHost.demo);
    final config = UserConfig.fromHomeHtml(await transport.getText(''));
    if (config == null) {
      throw const ApiException('Demo config is missing');
    }
    _replace(
      Session(
        account: Account.demo.copyWith(displayName: config.fullName),
        config: config,
        transport: transport,
      ),
    );
  }

  /// Switches to another saved account. Throws [PasswordNeeded] if its
  /// password was not saved.
  Future<LoginResult> switchTo(Account account) async {
    final password = await _store.password(account);
    if (password == null) throw PasswordNeeded(account);
    return signIn(
      host: account.host,
      username: account.username,
      password: password,
      remember: true,
    );
  }

  /// Signs out and forgets the current account (including its password).
  Future<void> signOut() async {
    final session = state;
    if (session == null) return;
    // Signed out on purpose: back to the welcome page, nothing pre-filled.
    // (Before _replace: the router redirects as soon as the state changes.)
    lastAccount = null;
    _replace(null); // also ends the session on the server
    if (!session.isDemo) {
      try {
        await SeenStore(
          ref.read(sharedPreferencesProvider),
          session.account.id,
        ).clear();
      } on Object {
        // no preferences (tests)
      }
      final saved = await _store.remove(session.account);
      ref.read(savedAccountsProvider.notifier).set(saved);
      if (ref.read(deleteOnSignOutProvider)) {
        await deleteOfflineData(ref.read, session.account.id);
      }
    }
  }

  /// Removes a saved account that is not the current one, with everything
  /// kept offline for it.
  Future<void> forget(Account account) async {
    final saved = await _store.remove(account);
    ref.read(savedAccountsProvider.notifier).set(saved);
    await deleteOfflineData(ref.read, account.id);
  }

  /// Nickname and colour of a saved account (only on this device).
  Future<void> updateLook(
    Account account, {
    required String? nickname,
    required int? color,
  }) async {
    if (account.isDemo) return;
    final current = (await _store.load())
        .where((a) => a.id == account.id)
        .firstOrNull;
    if (current == null) return;
    final saved = await _store.save(
      current.withLook(nickname: nickname, color: color),
    );
    ref.read(savedAccountsProvider.notifier).set(saved);
  }

  /// After a password change in the settings: update the stored password.
  Future<void> passwordChanged(String newPassword) async {
    final session = state;
    if (session == null || session.isDemo) return;
    _password = newPassword;
    await _store.save(session.account, password: newPassword);
  }

  /// Records user activity for the keep-alive.
  void touch() => _keeper?.touch();

  void _sessionLost() {
    final session = state;
    if (session == null) return;
    lastAccount = session.account;
    ref.read(authNoticeProvider.notifier).set(AuthNotice.sessionExpired);
    _replace(null);
  }

  void _replace(Session? next) {
    final previous = state;
    if (next == null) _password = null;
    _keeper?.stop();
    _keeper = null;
    if (previous != null && !previous.isDemo && previous != next) {
      unawaited(previous.auth.logout());
    }
    ref.read(netStatusProvider.notifier).reset();
    if (next != null) {
      lastAccount = next.isDemo ? lastAccount : next.account;
      if (!next.isDemo) {
        _keeper = SessionKeeper(
          auth: next.auth,
          autoLogout: Duration(seconds: next.config.autoLogoutSeconds ?? 300),
        )..start();
      }
    }
    state = next;
  }
}

final sessionProvider = NotifierProvider<SessionController, Session?>(
  SessionController.new,
);

/// Completes once saved accounts are loaded and the automatic sign-in (if
/// any) has finished. The router shows a splash screen until then.
final startupProvider = FutureProvider<void>(
  (ref) => ref.read(sessionProvider.notifier).restore(),
);

/// Keeps the server session alive while the user is active, using
/// `api/auth/extendSession` like the website does. Without user activity the
/// session is allowed to expire; the next request then signs in again.
class SessionKeeper {
  SessionKeeper({
    required this.auth,
    required this.autoLogout,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final now = _clock();
    _lastInteraction = now;
    _extendedFor = now;
    _expiresAt = now.add(autoLogout);
  }

  final AuthApi auth;
  final Duration autoLogout;
  final DateTime Function() _clock;

  Timer? _timer;
  late DateTime _lastInteraction;
  late DateTime _extendedFor;
  late DateTime _expiresAt;
  bool _busy = false;

  void start() =>
      _timer = Timer.periodic(const Duration(seconds: 20), (_) => tick());

  void stop() => _timer?.cancel();

  void touch() => _lastInteraction = _clock();

  @visibleForTesting
  Future<void> tick() async {
    if (_busy ||
        !shouldExtend(
          now: _clock(),
          expiresAt: _expiresAt,
          lastInteraction: _lastInteraction,
          extendedFor: _extendedFor,
        )) {
      return;
    }
    _busy = true;
    final interaction = _lastInteraction;
    try {
      _expiresAt =
          await auth.extendSession(interaction) ?? _clock().add(autoLogout);
      _extendedFor = interaction;
    } on Object {
      // Offline or already logged out: the next request re-logs in.
    } finally {
      _busy = false;
    }
  }

  /// Extend when the session ends within a minute and the user did something
  /// since the last extension.
  static bool shouldExtend({
    required DateTime now,
    required DateTime expiresAt,
    required DateTime lastInteraction,
    required DateTime extendedFor,
  }) =>
      lastInteraction.isAfter(extendedFor) &&
      expiresAt.difference(now) < const Duration(minutes: 1);
}
