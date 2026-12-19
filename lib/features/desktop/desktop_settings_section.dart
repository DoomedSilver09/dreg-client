import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'desktop_settings.dart';
import 'desktop_shell.dart';

/// Settings → Desktop (Windows and Linux only).
class DesktopSettingsSection extends ConsumerWidget {
  const DesktopSettingsSection({super.key, required this.header});

  /// The settings page's section heading.
  final Widget Function(String text) header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(desktopShellProvider).supported) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final s = ref.watch(desktopSettingsProvider);
    final c = ref.read(desktopSettingsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header(l10n.settingsDesktop),
        SwitchListTile(
          key: const Key('desktop.tray'),
          secondary: const Icon(Icons.move_to_inbox_outlined),
          title: Text(l10n.desktopTray),
          subtitle: Text(l10n.desktopTraySubtitle),
          value: s.tray,
          onChanged: c.setTray,
        ),
        SwitchListTile(
          key: const Key('desktop.autostart'),
          secondary: const Icon(Icons.power_settings_new),
          title: Text(l10n.desktopAutostart),
          subtitle: Text(l10n.desktopAutostartSubtitle),
          value: s.autostart,
          onChanged: c.setAutostart,
        ),
      ],
    );
  }
}
