import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/preferences.dart';

/// What to check for and how often. Stored in shared preferences so the
/// Android background task can read it too (no secrets in here).
class SyncSettings {
  const SyncSettings({
    this.refreshMinutes = 2,
    this.notify = true,
    this.grades = true,
    this.homework = true,
    this.messages = true,
    this.absences = true,
    this.hideDetails = false,
    this.background = true,
    this.allAccounts = true,
    this.testReminderHour = 18,
    this.mensaDays = const {},
    this.mensaHour = 9,
  });

  /// Weekdays (1 = Monday) with a canteen reminder; empty: off.
  final Set<int> mensaDays;
  final int mensaHour;

  ({Set<int> days, int hour})? get mensa =>
      mensaDays.isEmpty ? null : (days: mensaDays, hour: mensaHour);

  /// From this hour on, the evening before a test, one reminder; null off.
  final int? testReminderHour;

  static const reminderHours = [null, 16, 17, 18, 19, 20, 21];

  /// Automatic refresh while the app is open; 0 = off.
  final int refreshMinutes;

  /// Master switch for system notifications.
  final bool notify;
  final bool grades;

  /// Tests and homework.
  final bool homework;
  final bool messages;
  final bool absences;

  /// Lock-screen privacy: only "New grade", no subject or text.
  final bool hideDetails;

  /// Android: check every 15 minutes while the app is closed.
  final bool background;

  /// Several accounts saved (e.g. one per child): notify about all of them
  /// that have a saved password, not only the signed-in one.
  final bool allAccounts;

  static const refreshChoices = [0, 2, 5, 15];

  /// Spec: background sync at most every 15 minutes (also Android's minimum).
  static const backgroundInterval = Duration(minutes: 15);

  /// Desktop, window hidden in the tray (e.g. after autostart): the app
  /// still runs, so it checks every 5 minutes (the maintainer's choice; one
  /// light request, grades at most hourly).
  static const desktopHiddenInterval = Duration(minutes: 5);

  static const _p = 'sync.';

  static SyncSettings fromPrefs(SharedPreferences p) {
    final minutes = p.getInt('${_p}refreshMinutes');
    return SyncSettings(
      refreshMinutes: refreshChoices.contains(minutes) ? minutes! : 2,
      notify: p.getBool('${_p}notify') ?? true,
      grades: p.getBool('${_p}grades') ?? true,
      homework: p.getBool('${_p}homework') ?? true,
      messages: p.getBool('${_p}messages') ?? true,
      absences: p.getBool('${_p}absences') ?? true,
      hideDetails: p.getBool('${_p}hideDetails') ?? false,
      background: p.getBool('${_p}background') ?? true,
      allAccounts: p.getBool('${_p}allAccounts') ?? true,
      testReminderHour: switch (p.getInt('${_p}testReminderHour')) {
        null => 18,
        final h when reminderHours.contains(h) => h,
        _ => null, // -1: off
      },
      mensaDays: {
        for (final d in p.getStringList('${_p}mensaDays') ?? const <String>[])
          if (int.tryParse(d) case final n? when n >= 1 && n <= 7) n,
      },
      mensaHour: (p.getInt('${_p}mensaHour') ?? 9).clamp(6, 14),
    );
  }

  Future<void> save(SharedPreferences p) async {
    await p.setInt('${_p}refreshMinutes', refreshMinutes);
    await p.setBool('${_p}notify', notify);
    await p.setBool('${_p}grades', grades);
    await p.setBool('${_p}homework', homework);
    await p.setBool('${_p}messages', messages);
    await p.setBool('${_p}absences', absences);
    await p.setBool('${_p}hideDetails', hideDetails);
    await p.setBool('${_p}background', background);
    await p.setBool('${_p}allAccounts', allAccounts);
    await p.setInt('${_p}testReminderHour', testReminderHour ?? -1);
    await p.setStringList('${_p}mensaDays', [for (final d in mensaDays) '$d']);
    await p.setInt('${_p}mensaHour', mensaHour);
  }

  SyncSettings copyWith({
    int? refreshMinutes,
    bool? notify,
    bool? grades,
    bool? homework,
    bool? messages,
    bool? absences,
    bool? hideDetails,
    bool? background,
    bool? allAccounts,
    int? Function()? testReminderHour,
    Set<int>? mensaDays,
    int? mensaHour,
  }) => SyncSettings(
    refreshMinutes: refreshMinutes ?? this.refreshMinutes,
    notify: notify ?? this.notify,
    grades: grades ?? this.grades,
    homework: homework ?? this.homework,
    messages: messages ?? this.messages,
    absences: absences ?? this.absences,
    hideDetails: hideDetails ?? this.hideDetails,
    background: background ?? this.background,
    allAccounts: allAccounts ?? this.allAccounts,
    testReminderHour: testReminderHour != null
        ? testReminderHour()
        : this.testReminderHour,
    mensaDays: mensaDays ?? this.mensaDays,
    mensaHour: mensaHour ?? this.mensaHour,
  );
}

class SyncSettingsController extends Notifier<SyncSettings> {
  @override
  SyncSettings build() =>
      SyncSettings.fromPrefs(ref.watch(sharedPreferencesProvider));

  Future<void> update(SyncSettings Function(SyncSettings) change) async {
    state = change(state);
    await state.save(ref.read(sharedPreferencesProvider));
  }
}

final syncSettingsProvider =
    NotifierProvider<SyncSettingsController, SyncSettings>(
      SyncSettingsController.new,
    );
