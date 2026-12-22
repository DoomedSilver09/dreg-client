import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../app.dart' show currentLocalizations;
import '../../core/account_key.dart';
import '../../core/api/api_transport.dart';
import '../../core/api/auth_api.dart';
import '../../core/api/http_transport.dart';
import '../../l10n/app_localizations.dart';
import '../auth/accounts.dart';
import '../calendar/calendar_api.dart';
import '../dashboard/dashboard_api.dart';
import '../dashboard/dashboard_models.dart';
import '../grades/grades_api.dart';
import '../home_widgets/home_widgets.dart';
import '../notifications/server_notifications.dart';
import 'seen_store.dart';
import 'sync_engine.dart';
import 'sync_settings.dart';
import 'system_notifications.dart';

/// Schedules the Android background check. A no-op elsewhere: on Windows and
/// Linux the app checks while it runs (spec: periodic timer, tray later).
abstract interface class BackgroundScheduler {
  Future<void> enable();
  Future<void> disable();
}

class NoBackgroundScheduler implements BackgroundScheduler {
  const NoBackgroundScheduler();
  @override
  Future<void> enable() async {}
  @override
  Future<void> disable() async {}
}

class AndroidBackgroundScheduler implements BackgroundScheduler {
  static const _unique = 'dreg-sync';
  static bool _initialized = false;

  static Future<void> _init() async {
    if (_initialized) return;
    await Workmanager().initialize(backgroundSyncDispatcher);
    _initialized = true;
  }

  @override
  Future<void> enable() async {
    await _init();
    await Workmanager().registerPeriodicTask(
      _unique,
      'sync',
      frequency: SyncSettings.backgroundInterval,
      // Battery-friendly: only with a network, and not while the battery
      // is low. WorkManager keeps the schedule across restarts of the
      // phone, so this also "starts on boot".
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
  }

  @override
  Future<void> disable() async {
    await _init();
    await Workmanager().cancelByUniqueName(_unique);
  }
}

BackgroundScheduler platformBackgroundScheduler() =>
    !kIsWeb && Platform.isAndroid
    ? AndroidBackgroundScheduler()
    : const NoBackgroundScheduler();

/// In the background, all subjects are loaded at most this often.
const backgroundGradesEvery = Duration(hours: 1);

String _gradesAtKey(String accountId) =>
    'sync.bgGradesAt.${accountKey(accountId)}';

/// Written by the open app after each sync; the background task skips its
/// run while the app is open, so the two never sign in at the same time.
const foregroundSyncKey = 'sync.foregroundAt';

@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await runBackgroundSync();
    } on Object catch (e) {
      // Never log details: they could contain school data.
      debugPrint('dreg: background sync failed: ${e.runtimeType}');
    }
    return true; // no WorkManager retries: the next period comes anyway
  });
}

/// The background check: sign in with the saved password (only accounts
/// with "Stay signed in"), look for news, notify, sign out.
Future<void> runBackgroundSync({
  SharedPreferences? prefs,
  SecretStore? secrets,
  ApiTransport Function(String host)? transportFor,
  NotificationSink? sink,
  HomeWidgetSink? widgets,
  DateTime Function()? clock,
}) async {
  final now = (clock ?? DateTime.now)();
  prefs ??= await SharedPreferences.getInstance();
  await prefs.reload();
  final settings = SyncSettings.fromPrefs(prefs);
  if (!settings.background) return;
  // Notifications or a home-screen widget to fill: otherwise no reason to
  // ask the server anything.
  final homeWidgets = widgets ?? platformHomeWidgets();
  final placed = await homeWidgets.placed();
  if (!settings.notify && !placed) return;

  final foreground = prefs.getInt(foregroundSyncKey);
  if (foreground != null &&
      now.difference(DateTime.fromMillisecondsSinceEpoch(foreground)) <
          const Duration(minutes: 5)) {
    return; // the app is open and checks by itself
  }

  final preferences = prefs;
  final store = AccountStore(secrets ?? SecureSecretStore());
  final activeId = await store.activeId();
  final accounts = await store.load();
  final multiple = hasMultipleAccounts(accounts);
  final l10n = currentLocalizations(prefs);
  final notifications = sink ?? SystemNotifications();
  final transports = transportFor ?? HttpTransport.new;

  final active = accounts.where((a) => a.id == activeId).firstOrNull;
  if (active != null && !active.isDemo) {
    await checkSavedAccount(
      account: active,
      store: store,
      prefs: prefs,
      settings: settings,
      transportFor: transports,
      sink: notifications,
      l10n: l10n,
      now: now,
      named: multiple,
      widgets: placed
          ? (transport, days) => refreshHomeWidgets(
              sink: homeWidgets,
              prefs: preferences,
              accountId: active.id,
              upcoming: days,
              week: CalendarApi(transport).week,
              l10n: l10n,
              now: now,
              accountLabel: multiple ? active.label : null,
            )
          : null,
    );
  }
  if (!settings.notify || !settings.allAccounts) return;
  for (final other in otherAccountsToCheck(accounts, activeId)) {
    await checkSavedAccount(
      account: other,
      store: store,
      prefs: prefs,
      settings: settings,
      transportFor: transports,
      sink: notifications,
      l10n: l10n,
      now: now,
      named: true,
    );
  }
}

/// The saved accounts besides the signed-in one that "check all accounts"
/// looks at: real accounts with a saved password.
Iterable<Account> otherAccountsToCheck(
  List<Account> accounts,
  String? activeId,
) => accounts.where((a) => a.id != activeId && !a.isDemo && a.savePassword);

/// Signs in to [account] with its saved password (on its own connection,
/// so a session open in the app is not touched), looks for news, notifies
/// (titled with the account's name if [named]), fills the home-screen
/// widgets via [widgets], signs out. Two-factor accounts can't sign in
/// without a new code and are skipped. Never throws.
Future<void> checkSavedAccount({
  required Account account,
  required AccountStore store,
  required SharedPreferences prefs,
  required SyncSettings settings,
  required ApiTransport Function(String host) transportFor,
  required NotificationSink sink,
  required AppLocalizations l10n,
  required DateTime now,
  required bool named,
  Future<void> Function(ApiTransport transport, List<DashboardDay> upcoming)?
  widgets,
}) async {
  if (!settings.notify && widgets == null) return;
  try {
    final password = await store.password(account);
    if (password == null) return;
    final transport = transportFor(account.host);
    final auth = AuthApi(transport, origin: account.host);
    final login = await auth.login(account.username, password);
    if (login is! LoginSuccess) return;
    try {
      final config = login.config;
      List<DashboardDay>? upcoming;
      final outcome = await runSync(
        sources: SyncSources(
          notifications: NotificationsApi(transport).unread,
          upcoming: () async =>
              upcoming = await DashboardApi(transport).days(future: true),
          // Grades only matter for notifications.
          grades: settings.notify
              ? () => GradesApi(
                  transport,
                  studentId: config.userId,
                ).overview(config.currentSemester ?? 1)
              : null,
        ),
        seen: SeenStore(prefs, account.id),
        // The heavy part (semester switch + all subjects) at most hourly;
        // the bell still reports new grades on every check.
        gradesDue: switch (prefs.getInt(_gradesAtKey(account.id))) {
          null => true,
          final at =>
            now.difference(DateTime.fromMillisecondsSinceEpoch(at)) >=
                backgroundGradesEvery,
        },
        now: now,
        remindTestsAt: settings.notify ? settings.testReminderHour : null,
        mensa: settings.notify ? settings.mensa : null,
      );
      if (outcome.checkedGrades) {
        await prefs.setInt(
          _gradesAtKey(account.id),
          now.millisecondsSinceEpoch,
        );
      }
      if (upcoming case final days? when widgets != null && !outcome.failed) {
        await widgets(transport, days);
      }
      if (!settings.notify) return;
      final wanted = [
        ...outcome.fresh.where((i) => i.wantedBy(settings)),
        ...outcome.reminders,
      ];
      if (wanted.isEmpty) return;
      await sink.show(
        wanted,
        settings,
        l10n,
        account: named ? (id: account.id, label: account.label) : null,
      );
    } finally {
      await auth.logout();
    }
  } on Object catch (e) {
    debugPrint('dreg: checking an account failed: ${e.runtimeType}');
  }
}
