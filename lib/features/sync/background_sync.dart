import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Locale;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../app.dart' show resolveLocale;
import '../../core/api/api_transport.dart';
import '../../core/api/auth_api.dart';
import '../../core/api/http_transport.dart';
import '../../l10n/app_localizations.dart';
import '../auth/accounts.dart';
import '../dashboard/dashboard_api.dart';
import '../grades/grades_api.dart';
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
      constraints: Constraints(networkType: NetworkType.connected),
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
  DateTime Function()? clock,
}) async {
  final now = (clock ?? DateTime.now)();
  prefs ??= await SharedPreferences.getInstance();
  await prefs.reload();
  final settings = SyncSettings.fromPrefs(prefs);
  if (!settings.notify || !settings.background) return;

  final foreground = prefs.getInt(foregroundSyncKey);
  if (foreground != null &&
      now.difference(DateTime.fromMillisecondsSinceEpoch(foreground)) <
          const Duration(minutes: 5)) {
    return; // the app is open and checks by itself
  }

  final store = AccountStore(secrets ?? SecureSecretStore());
  final activeId = await store.activeId();
  final account = (await store.load())
      .where((a) => a.id == activeId)
      .firstOrNull;
  if (account == null || account.isDemo) return;
  final password = await store.password(account);
  if (password == null) return;

  final transport = (transportFor ?? HttpTransport.new)(account.host);
  final auth = AuthApi(transport, origin: account.host);
  final login = await auth.login(account.username, password);
  // Two-factor accounts can't sign in without a new code: nothing to do.
  if (login is! LoginSuccess) return;
  try {
    final config = login.config;
    final outcome = await runSync(
      sources: SyncSources(
        notifications: NotificationsApi(transport).unread,
        upcoming: () => DashboardApi(transport).days(future: true),
        grades: () => GradesApi(
          transport,
          studentId: config.userId,
        ).overview(config.currentSemester ?? 1),
      ),
      seen: SeenStore(prefs, account.id),
      gradesDue: true,
      now: now,
    );
    final wanted = outcome.fresh.where((i) => i.wantedBy(settings)).toList();
    if (wanted.isEmpty) return;
    final code = prefs.getString('settings.language');
    final locale = code != null
        ? Locale(code)
        : resolveLocale(
            PlatformDispatcher.instance.locales,
            AppLocalizations.supportedLocales,
          );
    await (sink ?? SystemNotifications()).show(
      wanted,
      settings,
      lookupAppLocalizations(locale),
    );
  } finally {
    await auth.logout();
  }
}
