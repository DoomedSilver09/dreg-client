import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform.dart';
import '../../core/preferences.dart';
import '../../l10n/app_localizations.dart';
import '../dashboard/dashboard_models.dart';
import '../dashboard/dashboard_providers.dart';

/// Upcoming tests and homework as all-day events in the app's own calendar
/// on the phone (Android). Opt-in; asks for the calendar permission when
/// turned on. Updated whenever the app refreshes its overview and the
/// entries changed; turning it off deletes the calendar again.
class PhoneCalendar {
  const PhoneCalendar();

  static const _channel = MethodChannel('dreg/system');

  bool get available => AppPlatform.isAndroid;

  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('calendarPermission') ?? false;
    } on Object {
      return false;
    }
  }

  /// "ok", "needsPermission" or "failed".
  Future<String> sync(List<Map<String, Object?>> events, String name) async {
    try {
      return await _channel.invokeMethod<String>('calendarSync', {
            'events': events,
            'name': name,
          }) ??
          'failed';
    } on Object {
      return 'failed';
    }
  }

  Future<void> remove() async {
    try {
      await _channel.invokeMethod<void>('calendarRemove');
    } on Object {
      // Nothing to remove.
    }
  }
}

final phoneCalendarProvider = Provider<PhoneCalendar>(
  (ref) => const PhoneCalendar(),
);

/// The events for [days]: everything except the student's own reminders,
/// at midnight UTC of the day (all-day events).
@visibleForTesting
List<Map<String, Object?>> phoneCalendarEvents(Iterable<DashboardDay> days) => [
  for (final d in days)
    for (final i in d.items)
      if (i.type != DashboardItemType.reminder)
        {
          'start': DateTime.utc(
            d.date.year,
            d.date.month,
            d.date.day,
          ).millisecondsSinceEpoch,
          'title': [i.subject, i.title].nonNulls.join(': '),
          'description': i.subtitle,
        },
];

class PhoneCalendarSync extends Notifier<bool> {
  static const _key = 'calendar.phoneSync';
  static const _hashKey = 'calendar.phoneHash';

  @override
  bool build() =>
      ref.read(phoneCalendarProvider).available &&
      (ref.watch(sharedPreferencesProvider).getBool(_key) ?? false);

  /// Turns it on (after the permission) or off (deletes the calendar).
  Future<bool> set(bool on, String calendarName) async {
    final cal = ref.read(phoneCalendarProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    if (on && !await cal.requestPermission()) return false;
    await prefs.setBool(_key, on);
    await prefs.remove(_hashKey);
    state = on;
    if (on) {
      try {
        await push(
          await ref.read(dashboardProvider(true).future),
          calendarName,
        );
      } on Object {
        // Next refresh.
      }
    } else {
      await cal.remove();
    }
    return true;
  }

  /// Writes [days] unless they are what was written last time.
  Future<void> push(List<DashboardDay> days, String calendarName) async {
    if (!state) return;
    final events = phoneCalendarEvents(days);
    final hash = base64Encode(utf8.encode(jsonEncode(events))).hashCode;
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getInt(_hashKey) == hash) return;
    final result = await ref
        .read(phoneCalendarProvider)
        .sync(events, calendarName);
    if (result == 'ok') {
      await prefs.setInt(_hashKey, hash);
    } else if (result == 'needsPermission') {
      // Permission taken away in the system settings: switch off.
      await prefs.setBool(_key, false);
      state = false;
    }
  }
}

final phoneCalendarSyncProvider = NotifierProvider<PhoneCalendarSync, bool>(
  PhoneCalendarSync.new,
);

/// Settings switch (Android only).
class PhoneCalendarTile extends ConsumerWidget {
  const PhoneCalendarTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.read(phoneCalendarProvider).available) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return SwitchListTile(
      key: const Key('sync.phoneCalendar'),
      secondary: const Icon(Icons.event_available_outlined),
      title: Text(l10n.phoneCalendarSync),
      subtitle: Text(l10n.phoneCalendarSyncSubtitle),
      value: ref.watch(phoneCalendarSyncProvider),
      onChanged: (on) async {
        final messenger = ScaffoldMessenger.of(context);
        final ok = await ref
            .read(phoneCalendarSyncProvider.notifier)
            .set(on, l10n.phoneCalendarName);
        if (!ok) {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.phoneCalendarDenied)),
          );
        }
      },
    );
  }
}
