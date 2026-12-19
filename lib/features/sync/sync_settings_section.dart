import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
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
