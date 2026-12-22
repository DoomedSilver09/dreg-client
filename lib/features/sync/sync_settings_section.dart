import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../calendar/phone_calendar.dart';
import '../../core/format.dart';
import '../../core/system_settings.dart';
import '../../l10n/app_localizations.dart';
import '../auth/account_look.dart';
import '../auth/session.dart';
import 'background_sync.dart';
import 'sync_controller.dart';
import 'sync_settings.dart';

/// "Refresh & notifications" in Settings.
class SyncSettingsSection extends ConsumerWidget {
  const SyncSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final s = ref.watch(syncSettingsProvider);
    final controller = ref.read(syncSettingsProvider.notifier);
    final session = ref.watch(sessionProvider);
    final status = ref.watch(syncControllerProvider);
    final canBackground =
        ref.watch(backgroundSchedulerProvider) is! NoBackgroundScheduler;

    void set(SyncSettings Function(SyncSettings) change) =>
        controller.update(change);

    final lastSync = status.lastSync;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.sync),
          title: Text(l10n.syncRefresh),
          subtitle: Text(
            s.refreshMinutes == 0
                ? l10n.syncRefreshOff
                : l10n.syncRefreshEvery(s.refreshMinutes),
          ),
          onTap: () => _pickInterval(context, ref, s.refreshMinutes),
        ),
        if (session != null)
          ListTile(
            leading: status.running
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            title: Text(l10n.syncNow),
            subtitle: Text(
              session.isDemo
                  ? l10n.syncDemoHint
                  : lastSync == null
                  ? l10n.syncNever
                  : l10n.syncLast(dayAndTime(l10n, lastSync)),
            ),
            enabled: !session.isDemo && !status.running,
            onTap: () => ref.read(syncControllerProvider.notifier).syncNow(),
          ),
        SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: Text(l10n.syncNotify),
          subtitle: Text(l10n.syncNotifySubtitle),
          value: s.notify,
          onChanged: (v) async {
            set((s) => s.copyWith(notify: v));
            if (!v) return;
            final messenger = ScaffoldMessenger.of(context);
            final denied = l10n.syncPermissionDenied;
            final ok = await ref
                .read(syncControllerProvider.notifier)
                .requestPermission();
            if (!ok) {
              messenger.showSnackBar(SnackBar(content: Text(denied)));
            }
          },
        ),
        for (final (title, value, change) in [
          (l10n.syncGrades, s.grades, (bool v) => s.copyWith(grades: v)),
          (l10n.syncHomework, s.homework, (bool v) => s.copyWith(homework: v)),
          (l10n.syncMessages, s.messages, (bool v) => s.copyWith(messages: v)),
          (l10n.syncAbsences, s.absences, (bool v) => s.copyWith(absences: v)),
        ])
          CheckboxListTile(
            contentPadding: const EdgeInsets.only(left: 72, right: 16),
            title: Text(title),
            value: value,
            onChanged: s.notify ? (v) => set((_) => change(v ?? false)) : null,
          ),
        SwitchListTile(
          secondary: const Icon(Icons.visibility_off_outlined),
          title: Text(l10n.syncHideDetails),
          subtitle: Text(l10n.syncHideDetailsSubtitle),
          value: s.hideDetails,
          onChanged: s.notify
              ? (v) => set((s) => s.copyWith(hideDetails: v))
              : null,
        ),
        const PhoneCalendarTile(),
        ListTile(
          key: const Key('sync.mensa'),
          enabled: s.notify,
          leading: const Icon(Icons.restaurant),
          title: Text(l10n.syncMensa),
          subtitle: Text(
            s.mensaDays.isEmpty
                ? l10n.syncTestReminderOff
                : l10n.syncMensaAt(
                    [
                      for (final d in (s.mensaDays.toList()..sort()))
                        DateFormat.E(l10n.localeName)
                            .format(DateTime(2024, 1, d)),
                    ].join(', '),
                    '${s.mensaHour}:00',
                  ),
          ),
          onTap: s.notify ? () => _pickMensa(context, s, set) : null,
        ),
        ListTile(
          key: const Key('sync.testReminder'),
          enabled: s.notify,
          leading: const Icon(Icons.alarm),
          title: Text(l10n.syncTestReminder),
          subtitle: Text(
            s.testReminderHour == null
                ? l10n.syncTestReminderOff
                : l10n.syncTestReminderAt('${s.testReminderHour}:00'),
          ),
          trailing: DropdownButton<int>(
            value: s.testReminderHour ?? -1,
            onChanged: s.notify
                ? (h) => set(
                    (s) =>
                        s.copyWith(testReminderHour: () => h == -1 ? null : h),
                  )
                : null,
            items: [
              for (final h in SyncSettings.reminderHours)
                DropdownMenuItem(
                  value: h ?? -1,
                  child: Text(
                    h == null ? l10n.syncTestReminderOffShort : '$h:00',
                  ),
                ),
            ],
          ),
        ),
        if (ref.watch(multipleAccountsProvider))
          SwitchListTile(
            key: const Key('sync.allAccounts'),
            secondary: const Icon(Icons.groups_outlined),
            title: Text(l10n.syncAllAccounts),
            subtitle: Text(l10n.syncAllAccountsSubtitle),
            value: s.allAccounts,
            onChanged: s.notify
                ? (v) => set((s) => s.copyWith(allAccounts: v))
                : null,
          ),
        if (canBackground)
          SwitchListTile(
            secondary: const Icon(Icons.schedule),
            title: Text(l10n.syncBackground),
            subtitle: Text(l10n.syncBackgroundSubtitle),
            value: s.background,
            // Also fills the home-screen widgets, so not tied to
            // notifications.
            onChanged: (v) => set((s) => s.copyWith(background: v)),
          ),
        if (canBackground && s.background) const _BatteryHint(),
      ],
    );
  }

  Future<void> _pickInterval(
    BuildContext context,
    WidgetRef ref,
    int current,
  ) async {
    final l10n = AppLocalizations.of(context);
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.syncRefresh),
        children: [
          for (final m in SyncSettings.refreshChoices)
            ListTile(
              title: Text(
                m == 0 ? l10n.syncRefreshOff : l10n.syncRefreshMinutes(m),
              ),
              trailing: m == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(ctx).pop(m),
            ),
        ],
      ),
    );
    if (picked != null) {
      await ref
          .read(syncSettingsProvider.notifier)
          .update((s) => s.copyWith(refreshMinutes: picked));
    }
  }
}

/// Android: when battery optimisation is on, the background check may be
/// delayed for hours or stopped. Shows a shortcut to switch it off.
class _BatteryHint extends StatefulWidget {
  const _BatteryHint();

  @override
  State<_BatteryHint> createState() => _BatteryHintState();
}

class _BatteryHintState extends State<_BatteryHint> {
  static const _system = SystemSettings();
  bool _optimized = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _check();
    // Back from the system settings: look again.
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final v = await _system.batteryOptimized() ?? false;
    if (mounted && v != _optimized) setState(() => _optimized = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!_optimized) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: const Key('sync.batteryHint'),
      leading: Icon(Icons.battery_alert_outlined, color: scheme.tertiary),
      title: Text(l10n.syncBatteryHint),
      subtitle: Text(l10n.syncBatteryHintSubtitle),
      trailing: const Icon(Icons.open_in_new),
      onTap: _system.openAppSettings,
    );
  }
}

Future<void> _pickMensa(
  BuildContext context,
  SyncSettings current,
  void Function(SyncSettings Function(SyncSettings)) set,
) async {
  final l10n = AppLocalizations.of(context);
  final picked = await showDialog<({Set<int> days, int hour})>(
    context: context,
    builder: (context) {
      var days = {...current.mensaDays};
      var hour = current.mensaHour;
      return StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(l10n.syncMensa),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.syncMensaExplain),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 6; d++)
                    FilterChip(
                      key: Key('mensa.day.$d'),
                      // 1 Jan 2024 was a Monday.
                      label: Text(
                        DateFormat.E(l10n.localeName)
                            .format(DateTime(2024, 1, d)),
                      ),
                      selected: days.contains(d),
                      onSelected: (on) =>
                          setState(() => on ? days.add(d) : days.remove(d)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButton<int>(
                value: hour,
                onChanged: (h) => setState(() => hour = h ?? hour),
                items: [
                  for (var h = 6; h <= 14; h++)
                    DropdownMenuItem(value: h, child: Text('$h:00')),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('mensa.save'),
              onPressed: () => Navigator.pop(context, (days: days, hour: hour)),
              child: Text(l10n.save),
            ),
          ],
        ),
      );
    },
  );
  if (picked != null) {
    set((s) => s.copyWith(mensaDays: picked.days, mensaHour: picked.hour));
  }
}
