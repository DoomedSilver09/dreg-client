import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app.dart' show appLocalizations;
import '../../core/db/offline_data.dart';
import '../../core/api/date_shift.dart';
import '../../core/preferences.dart';
import '../absences/absences_providers.dart';
import '../auth/accounts.dart';
import '../auth/session.dart';
import '../calendar/calendar_api.dart';
import '../calendar/calendar_providers.dart';
import '../dashboard/dashboard_api.dart';
import '../dashboard/dashboard_models.dart';
import '../dashboard/dashboard_providers.dart';
import '../grades/grades_providers.dart';
import '../home_widgets/home_widgets.dart';
import '../notifications/notifications_providers.dart';
import '../notifications/server_notifications.dart';
import '../messages/messages_providers.dart';
import '../profile/profile_providers.dart';
import 'background_sync.dart';
import 'seen_store.dart';
import 'sync_engine.dart';
import 'sync_settings.dart';
import 'system_notifications.dart';
import 'whats_new.dart';

final notificationSinkProvider = Provider<NotificationSink>(
  (ref) => SystemNotifications(),
);

final backgroundSchedulerProvider = Provider<BackgroundScheduler>(
  (ref) => platformBackgroundScheduler(),
);

/// When each dashboard/grade item was first seen by the app (null: it
/// already existed at the first sync). Refreshed after every sync.
/// What was new, as saved by the syncs (see [SeenStore.history]).
final newsHistoryProvider = Provider<List<({NewsItem item, DateTime noticed})>>(
  (ref) {
    ref.watch(syncControllerProvider.select((s) => s.lastSync));
    final session = ref.watch(sessionProvider);
    if (session == null || session.isDemo) return const [];
    return SeenStore(
      ref.watch(sharedPreferencesProvider),
      session.account.id,
    ).history();
  },
);

final firstSeenProvider = Provider<Map<String, DateTime?>>((ref) {
  ref.watch(syncControllerProvider.select((s) => s.lastSync));
  final session = ref.watch(sessionProvider);
  if (session == null || session.isDemo) return const {};
  return SeenStore(
    ref.watch(sharedPreferencesProvider),
    session.account.id,
  ).firstSeen();
});

class SyncStatus {
  const SyncStatus({
    this.lastSync,
    this.lastGrades,
    this.failures = 0,
    this.running = false,
    this.unseen = 0,
    this.nextSync,
  });

  final DateTime? lastSync;
  final DateTime? lastGrades;

  /// Failed syncs in a row (for backoff).
  final int failures;
  final bool running;

  /// New items found since the news page was last opened (badge).
  final int unseen;
  final DateTime? nextSync;

  SyncStatus copyWith({
    DateTime? lastSync,
    DateTime? lastGrades,
    int? failures,
    bool? running,
    int? unseen,
    DateTime? Function()? nextSync,
  }) => SyncStatus(
    lastSync: lastSync ?? this.lastSync,
    lastGrades: lastGrades ?? this.lastGrades,
    failures: failures ?? this.failures,
    running: running ?? this.running,
    unseen: unseen ?? this.unseen,
    nextSync: nextSync != null ? nextSync() : this.nextSync,
  );
}

/// Delay until the next sync: the chosen interval while the app is in
/// front, 5 minutes while a desktop window is hidden, nothing while an
/// Android app is in the background (the background task takes over).
/// Failures double the delay, up to 30 minutes.
@visibleForTesting
Duration? nextDelay({
  required int refreshMinutes,
  required bool visible,
  required bool desktop,
  required int failures,
}) {
  final Duration base;
  if (visible) {
    if (refreshMinutes == 0) return null;
    base = Duration(minutes: refreshMinutes);
  } else {
    if (!desktop) return null;
    base = SyncSettings.desktopHiddenInterval;
  }
  if (failures == 0) return base;
  const cap = Duration(minutes: 30);
  final backoff = base * (1 << failures.clamp(0, 5));
  return backoff > cap ? cap : backoff;
}

/// Refreshes the data while the app runs and notifies about news.
class SyncController extends Notifier<SyncStatus> {
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _visible = true;

  static bool get _desktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  @override
  SyncStatus build() {
    final session = ref.watch(sessionProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _lifecycle?.dispose();
    });
    ref.listen(syncSettingsProvider, (previous, next) {
      _schedule();
      if (previous?.notify != next.notify ||
          previous?.background != next.background) {
        unawaited(_updateBackground());
      }
    });
    if (session == null || session.isDemo) {
      Future.microtask(_updateBackground);
      return const SyncStatus();
    }

    _lifecycle = AppLifecycleListener(
      onStateChange: (s) => windowVisible(
        s == AppLifecycleState.resumed || s == AppLifecycleState.inactive,
      ),
    );
    Future.microtask(() async {
      _schedule();
      await _askPermissionOnce();
      await _updateBackground();
    });
    return const SyncStatus();
  }

  /// The window was shown or hidden (app lifecycle, or the desktop tray:
  /// hidden there, the app checks every 5 minutes).
  void windowVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    // Coming back after a while: check right away (if it's been long).
    final last = stateOrNull?.lastSync;
    final interval = ref.read(syncSettingsProvider).refreshMinutes;
    if (visible &&
        interval > 0 &&
        last != null &&
        DateTime.now().difference(last) > Duration(minutes: interval)) {
      unawaited(syncNow());
    } else {
      _schedule();
    }
  }

  void _schedule() {
    _timer?.cancel();
    final session = ref.read(sessionProvider);
    if (session == null || session.isDemo) return;
    final delay = nextDelay(
      refreshMinutes: ref.read(syncSettingsProvider).refreshMinutes,
      visible: _visible,
      desktop: _desktop,
      failures: stateOrNull?.failures ?? 0,
    );
    if (stateOrNull != null) {
      state = state.copyWith(
        nextSync: () => delay == null ? null : DateTime.now().add(delay),
      );
    }
    if (delay != null) _timer = Timer(delay, () => unawaited(syncNow()));
  }

  /// Android 13+: ask for the notification permission after the first real
  /// sign-in (once; later only when switched on in Settings).
  Future<void> _askPermissionOnce() async {
    const key = 'sync.permissionAsked';
    final prefs = ref.read(sharedPreferencesProvider);
    if (!ref.read(syncSettingsProvider).notify || prefs.getBool(key) == true) {
      return;
    }
    await prefs.setBool(key, true);
    await requestPermission();
  }

  /// Returns whether notifications may be shown.
  Future<bool> requestPermission() async {
    try {
      return await ref.read(notificationSinkProvider).requestPermission();
    } on Object {
      return false;
    }
  }

  Future<void> _updateBackground() async {
    final session = ref.read(sessionProvider);
    final settings = ref.read(syncSettingsProvider);
    final scheduler = ref.read(backgroundSchedulerProvider);
    try {
      final wanted =
          settings.background &&
          (settings.notify ||
              (_widgetsPlaced ??= await ref
                  .read(homeWidgetsProvider)
                  .placed()));
      // The signed-in account, or (check all accounts) another one, needs
      // a saved password: the background check signs in by itself.
      final canSignIn =
          session != null &&
          !session.isDemo &&
          (session.account.savePassword ||
              (settings.notify &&
                  settings.allAccounts &&
                  otherAccountsToCheck(
                    ref.read(savedAccountsProvider),
                    session.account.id,
                  ).isNotEmpty));
      if (canSignIn && wanted) {
        await scheduler.enable();
      } else {
        await scheduler.disable();
      }
    } on Object catch (e) {
      debugPrint('dreg: background scheduling failed: ${e.runtimeType}');
    }
  }

  /// Runs one sync now (also from "Refresh now" in Settings).
  Future<void> syncNow() async {
    final session = ref.read(sessionProvider);
    if (session == null || session.isDemo || state.running) return;
    _timer?.cancel();
    state = state.copyWith(running: true);
    final now = DateTime.now();
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.reload(); // the background task may have written
    final semester = session.config.currentSemester ?? 1;
    final last = state.lastGrades;
    List<DashboardDay>? upcoming;
    final outcome = await runSync(
      // Straight from the server (this also updates the offline copy); open
      // pages get the fresh data without asking again.
      sources: SyncSources(
        notifications: () async {
          final v = await NotificationsApi(session.transport).unread();
          if (ref.read(serverNotificationsProvider.exists)) {
            ref.read(serverNotificationsProvider.notifier).setFresh(v);
          }
          return v;
        },
        upcoming: () async {
          final v = await DashboardApi(session.transport).days(future: true);
          if (ref.read(dashboardProvider(true).exists)) {
            ref.read(dashboardProvider(true).notifier).setFresh(v);
          }
          return upcoming = v;
        },
        grades: () async {
          final v = await ref.read(gradesApiProvider).overview(semester);
          if (ref.read(gradesOverviewProvider(semester).exists)) {
            ref.read(gradesOverviewProvider(semester).notifier).setFresh(v);
          }
          return v;
        },
      ),
      seen: SeenStore(prefs, session.account.id),
      gradesDue:
          last == null ||
          now.difference(last) >= SyncSettings.backgroundInterval,
      now: now,
      remindTestsAt: ref.read(syncSettingsProvider).testReminderHour,
      mensa: ref.read(syncSettingsProvider).mensa,
    );
    // The user may have signed out meanwhile.
    if (!ref.mounted || ref.read(sessionProvider) != session) return;
    await prefs.setInt(foregroundSyncKey, now.millisecondsSinceEpoch);
    await _notify([...outcome.fresh, ...outcome.reminders]);
    state = state.copyWith(
      running: false,
      lastSync: outcome.failed ? null : now,
      lastGrades: outcome.checkedGrades ? now : null,
      failures: outcome.failed ? state.failures + 1 : 0,
      unseen: state.unseen + outcome.fresh.length,
    );
    _schedule();
    if (upcoming case final days? when !outcome.failed) {
      await _refreshWidgets(session, days);
    }
    // Hidden (tray, minimised): only the light check, to save power.
    if (!outcome.failed && _visible) await _saveForOffline(session);
    if (!outcome.failed) await _checkOtherAccounts(session, now);
  }

  DateTime? _othersCheckedAt;

  /// "Check all accounts": while the app runs, the other saved accounts
  /// (with a saved password) are checked every 15 minutes, each on its own
  /// connection, one after the other.
  Future<void> _checkOtherAccounts(Session session, DateTime now) async {
    final settings = ref.read(syncSettingsProvider);
    if (!settings.notify || !settings.allAccounts) return;
    if (_othersCheckedAt case final last?
        when now.difference(last) < SyncSettings.backgroundInterval) {
      return;
    }
    final others = otherAccountsToCheck(
      ref.read(savedAccountsProvider),
      session.account.id,
    ).toList();
    if (others.isEmpty) return;
    _othersCheckedAt = now;
    final prefs = ref.read(sharedPreferencesProvider);
    for (final account in others) {
      if (!ref.mounted || ref.read(sessionProvider) != session) return;
      await checkSavedAccount(
        account: account,
        store: ref.read(accountStoreProvider),
        prefs: prefs,
        settings: settings,
        transportFor: ref.read(transportFactoryProvider),
        sink: ref.read(notificationSinkProvider),
        l10n: appLocalizations(prefs),
        now: now,
        named: true,
      );
    }
  }

  /// Whether a home-screen widget is placed (null: not asked yet).
  bool? _widgetsPlaced;

  Future<void> _refreshWidgets(
    Session session,
    List<DashboardDay> upcoming,
  ) async {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final placed = await refreshHomeWidgets(
        sink: ref.read(homeWidgetsProvider),
        prefs: prefs,
        accountId: session.account.id,
        upcoming: upcoming,
        week: CalendarApi(session.transport).week,
        l10n: appLocalizations(prefs),
        now: DateTime.now(),
        stillCurrent: () => ref.mounted && ref.read(sessionProvider) == session,
        accountLabel: _notifyAccount()?.label,
      );
      if (ref.mounted && placed != _widgetsPlaced) {
        _widgetsPlaced = placed;
        // A widget alone is reason enough for the background check.
        await _updateBackground();
      }
    } on Object catch (e) {
      debugPrint('dreg: home widgets failed: ${e.runtimeType}');
    }
  }

  static const offlineSaveEvery = Duration(hours: 6);

  /// Every few hours, also loads what the sync does not (absences,
  /// messages, profile, this and next week's timetable, past homework), so
  /// those pages work offline even if never opened. One request after the
  /// other; failures are ignored.
  Future<void> _saveForOffline(Session session) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final key = offlineSavedKey(session.account.id);
    final last = prefs.getInt(key);
    final now = DateTime.now();
    if (last != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) <
            offlineSaveEvery) {
      return;
    }
    await prefs.setInt(key, now.millisecondsSinceEpoch);
    final t = session.transport;
    final monday = mondayOf(now);
    final next = monday.add(const Duration(days: 7));
    Future<void> step<T>(
      Future<T> Function() load,
      void Function(T value) show,
    ) async {
      if (!ref.mounted || ref.read(sessionProvider) != session) return;
      try {
        show(await load());
      } on Object catch (e) {
        debugPrint('dreg: saving for offline failed: ${e.runtimeType}');
      }
    }

    await step(() => AbsencesApi(t).load(), (v) {
      if (ref.read(absencesProvider.exists)) {
        ref.read(absencesProvider.notifier).setFresh(v);
      }
    });
    await step(() => MessagesApi(t).list(), (v) {
      if (ref.read(messagesProvider.exists)) {
        ref.read(messagesProvider.notifier).setFresh(v);
      }
    });
    await step(() => ProfileApi(t).load(), (v) {
      if (ref.read(profileProvider.exists)) {
        ref.read(profileProvider.notifier).setFresh(v);
      }
    });
    for (final week in [monday, next]) {
      await step(() => CalendarApi(t).week(week), (v) {
        if (ref.read(calendarWeekProvider(week).exists)) {
          ref.read(calendarWeekProvider(week).notifier).setFresh(v);
        }
      });
    }
    await step(() => DashboardApi(t).days(future: false), (v) {
      if (ref.read(dashboardProvider(false).exists)) {
        ref.read(dashboardProvider(false).notifier).setFresh(v);
      }
    });
  }

  Future<void> _notify(List<NewsItem> fresh) async {
    final settings = ref.read(syncSettingsProvider);
    if (!settings.notify) return;
    final wanted = fresh.where((i) => i.wantedBy(settings)).toList();
    if (wanted.isEmpty) return;
    final l10n = appLocalizations(ref.read(sharedPreferencesProvider));
    await ref
        .read(notificationSinkProvider)
        .show(wanted, settings, l10n, account: _notifyAccount());
  }

  /// With several saved accounts: the signed-in one, for notifications and
  /// widgets to name.
  NotifyAccount? _notifyAccount() {
    final saved = ref.read(savedAccountsProvider);
    if (!hasMultipleAccounts(saved)) return null;
    final id = ref.read(sessionProvider)?.account.id;
    final account = saved.where((a) => a.id == id).firstOrNull;
    return account == null ? null : (id: account.id, label: account.label);
  }

  /// The news page was opened.
  void markSeen() {
    if (state.unseen != 0) state = state.copyWith(unseen: 0);
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);
