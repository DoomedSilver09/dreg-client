import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../sync/sync_controller.dart';
import 'desktop_settings.dart';
import 'desktop_shell.dart';

/// Connects the desktop tray and window to the app: applies the settings,
/// answers the tray menu, keeps the tooltip's count of new entries, and
/// tells the sync when the window is hidden. Does nothing on Android.
class DesktopHost extends ConsumerStatefulWidget {
  const DesktopHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DesktopHost> createState() => _DesktopHostState();
}

class _DesktopHostState extends ConsumerState<DesktopHost> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool _applied = false;

  DesktopShell get _shell => ref.read(desktopShellProvider);

  @override
  void initState() {
    super.initState();
    if (!_shell.supported) return;
    _subscriptions
      ..add(_shell.actions.listen(_onAction))
      ..add(
        _shell.visibility.listen(
          (v) => ref.read(syncControllerProvider.notifier).windowVisible(v),
        ),
      );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shell.supported) unawaited(_apply());
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  Future<void> _apply() async {
    final settings = ref.read(desktopSettingsProvider);
    final shown = await _shell.apply(
      tray: settings.tray,
      autostart: settings.autostart,
      l10n: AppLocalizations.of(context),
    );
    if (_applied) return;
    _applied = true;
    if (!ref.read(startHiddenProvider)) return;
    if (shown) {
      // Started by autostart into the tray: check in the slow rhythm.
      ref.read(syncControllerProvider.notifier).windowVisible(false);
    } else {
      // No tray to come back from: show the window after all.
      _shell.showWindow();
    }
  }

  void _onAction(TrayAction action) {
    switch (action) {
      case TrayAction.open:
        _shell.showWindow();
      case TrayAction.refresh:
        unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      case TrayAction.quit:
        _shell.quit();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_shell.supported) {
      ref.listen(desktopSettingsProvider, (_, _) => unawaited(_apply()));
      ref.listen(syncControllerProvider.select((s) => s.unseen), (_, n) {
        final l10n = AppLocalizations.of(context);
        _shell.setTooltip(n == 0 ? l10n.appTitle : l10n.trayTooltipUnseen(n));
      });
    }
    return widget.child;
  }
}
