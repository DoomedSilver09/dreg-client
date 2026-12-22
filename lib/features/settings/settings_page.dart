import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/links.dart';
import '../../l10n/app_localizations.dart';
import '../auth/password_dialogs.dart';
import '../auth/session.dart';
import '../auth/unofficial_notice.dart';
import '../../core/db/offline_data.dart';
import '../desktop/desktop_settings_section.dart';
import '../sync/sync_settings_section.dart';
import '../lock/app_lock.dart';
import 'settings.dart';
import 'update.dart';
import 'update_flow.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final session = ref.watch(sessionProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSettings)),
      body: _Centered(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _Header(l10n.settingsAppearance),
            ListTile(
              key: const Key('settings.design'),
              leading: const Icon(Icons.landscape_outlined),
              title: Text(l10n.settingsDesign),
              subtitle: Text(_designName(l10n, settings.design)),
              onTap: () => _pickDesign(context, ref, settings.design),
            ),
            const AppLockTile(),
            ListTile(
              key: const Key('settings.accent'),
              leading: Icon(
                Icons.circle,
                color: settings.accent == null
                    ? Theme.of(context).colorScheme.primary
                    : Color(settings.accent!),
              ),
              title: Text(l10n.settingsAccent),
              subtitle: Text(
                settings.accent == null ? l10n.accentDesign : l10n.accentOwn,
              ),
              onTap: () => _pickAccent(context, ref, settings.accent),
            ),
            ListTile(
              leading: const Icon(Icons.brightness_6_outlined),
              title: Text(l10n.settingsTheme),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text(l10n.themeSystem),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text(l10n.themeLight),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text(l10n.themeDark),
                    ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (s) => controller.setThemeMode(s.first),
                ),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.contrast),
              title: Text(l10n.settingsAmoled),
              subtitle: Text(l10n.settingsAmoledSubtitle),
              value: settings.amoled,
              onChanged: settings.themeMode == ThemeMode.light
                  ? null
                  : controller.setAmoled,
            ),
            ListTile(
              leading: const Icon(Icons.language),
              title: Text(l10n.settingsLanguage),
              subtitle: Text(_languageName(l10n, settings.languageCode)),
              onTap: () => _pickLanguage(context, ref, settings.languageCode),
            ),
            if (session != null && !session.isDemo) ...[
              _Header(l10n.settingsAccount),
              ListTile(
                leading: const Icon(Icons.password),
                title: Text(l10n.passwordChangeTitle),
                subtitle: Text(session.account.username),
                onTap: () => changePassword(context, ref, session),
              ),
            ],
            _Header(l10n.settingsSync),
            const SyncSettingsSection(),
            DesktopSettingsSection(header: _Header.new),
            _Header(l10n.settingsOffline),
            SwitchListTile(
              secondary: const Icon(Icons.delete_sweep_outlined),
              title: Text(l10n.offlineDeleteOnSignOut),
              subtitle: Text(l10n.offlineDeleteOnSignOutSubtitle),
              value: ref.watch(deleteOnSignOutProvider),
              onChanged: ref.read(deleteOnSignOutProvider.notifier).set,
            ),
            if (session != null && !session.isDemo)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(l10n.offlineDeleteNow),
                subtitle: Text(l10n.offlineDeleteNowSubtitle),
                onTap: () => _deleteOfflineNow(context, ref, session),
              ),
            _Header(l10n.settingsUpdates),
            SwitchListTile(
              secondary: const Icon(Icons.system_update_outlined),
              title: Text(l10n.settingsUpdateCheck),
              subtitle: Text(l10n.settingsUpdateCheckSubtitle),
              value: settings.updateCheck,
              onChanged: controller.setUpdateCheck,
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: Text(l10n.settingsCheckNow),
              onTap: () => _checkNow(context, ref),
            ),
            _Header(l10n.settingsAbout),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(l10n.settingsVersion),
              subtitle: const Text(AppInfo.version),
            ),
            ListTile(
              leading: const Icon(Icons.gpp_maybe_outlined),
              title: Text(l10n.noticeTitle),
              onTap: () => showUnofficialNotice(context),
            ),
            ListTile(
              leading: const Icon(Icons.code),
              title: Text(l10n.settingsSourceCode),
              subtitle: const Text(AppInfo.repoUrl),
              onTap: () => openLink(context, AppInfo.repoUrl),
            ),
            ListTile(
              leading: const Icon(Icons.balance),
              title: Text(l10n.settingsLicense),
              subtitle: const Text('GPL-3.0-or-later'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(l10n.settingsLicenses),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'dreg-client',
                applicationVersion: AppInfo.version,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _languageName(AppLocalizations l10n, String? code) =>
      switch (code) {
        'de' => l10n.languageGerman,
        'it' => l10n.languageItalian,
        'en' => l10n.languageEnglish,
        _ => l10n.languageSystem,
      };

  Future<void> _pickLanguage(
    BuildContext context,
    WidgetRef ref,
    String? current,
  ) async {
    final l10n = AppLocalizations.of(context);
    // Wrapped in a record so "system language" (null) can be told apart from
    // a dismissed dialog.
    final picked = await showDialog<({String? code})>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.settingsLanguage),
        children: [
          for (final code in <String?>[null, ...AppSettings.supportedLanguages])
            ListTile(
              title: Text(_languageName(l10n, code)),
              trailing: code == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop((code: code)),
            ),
        ],
      ),
    );
    if (picked != null) {
      await ref.read(settingsProvider.notifier).setLanguage(picked.code);
    }
  }

  Future<void> _deleteOfflineNow(
    BuildContext context,
    WidgetRef ref,
    Session session,
  ) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.offlineDeleteNow),
        content: Text(l10n.offlineDeleteNowConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await deleteOfflineData(ref.read, session.account.id);
    messenger.showSnackBar(SnackBar(content: Text(l10n.offlineDeleted)));
  }

  Future<void> _checkNow(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final checker = ref.read(updateCheckerProvider);
    if (!checker.canCheck) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.updateDevBuild)));
      return;
    }
    try {
      final info = await checker.fetchLatest();
      if (!context.mounted) return;
      if (info == null) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.updateUpToDate)));
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.updateAvailable(info.version)),
            action: SnackBarAction(
              label: updateLabel(l10n, info),
              onPressed: () => startUpdate(context, info),
            ),
          ),
        );
      }
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.updateCheckFailed)));
    }
  }
}

/// Keeps the list readable on wide windows.
class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: child,
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

String _designName(AppLocalizations l10n, DesignChoice d) => switch (d) {
  DesignChoice.auto => l10n.designAuto,
  DesignChoice.jordan => l10n.designJordan,
  DesignChoice.zion => l10n.designZion,
  DesignChoice.classic => l10n.designClassic,
};

Future<void> _pickAccent(
  BuildContext context,
  WidgetRef ref,
  int? current,
) async {
  final l10n = AppLocalizations.of(context);
  final scheme = Theme.of(context).colorScheme;
  // -1: the design's own colours.
  final picked = await showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.settingsAccent),
      content: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final c in [null, ...AppSettings.accents])
            InkResponse(
              key: Key('accent.${c ?? 'design'}'),
              onTap: () => Navigator.pop(context, c ?? -1),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c == null ? scheme.surfaceContainerHighest : Color(c),
                  border: Border.all(
                    color: current == c ? scheme.onSurface : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: c == null
                    ? Tooltip(
                        message: l10n.accentDesign,
                        child: const Icon(Icons.auto_awesome_outlined),
                      )
                    : null,
              ),
            ),
        ],
      ),
    ),
  );
  if (picked != null) {
    await ref
        .read(settingsProvider.notifier)
        .setAccent(picked == -1 ? null : picked);
  }
}

Future<void> _pickDesign(
  BuildContext context,
  WidgetRef ref,
  DesignChoice current,
) async {
  final l10n = AppLocalizations.of(context);
  final picked = await showDialog<DesignChoice>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l10n.settingsDesign),
      children: [
        RadioGroup<DesignChoice>(
          groupValue: current,
          onChanged: (v) => Navigator.pop(context, v),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final d in DesignChoice.values)
                RadioListTile<DesignChoice>(
                  key: Key('design.${d.name}'),
                  value: d,
                  title: Text(_designName(l10n, d)),
                  subtitle: d == DesignChoice.auto
                      ? Text(l10n.designAutoSubtitle)
                      : null,
                ),
            ],
          ),
        ),
      ],
    ),
  );
  if (picked != null) {
    await ref.read(settingsProvider.notifier).setDesign(picked);
  }
}
