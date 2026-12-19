import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as win;

import '../../l10n/app_localizations.dart';

/// What the tray menu asks the app to do.
enum TrayAction { open, refresh, quit }

/// The desktop window and tray (Windows and Linux). Everything
/// platform-specific about them is behind this interface; the app uses
/// [NoDesktopShell] on Android and in tests.
abstract interface class DesktopShell {
  /// Whether this platform has a tray and autostart at all.
  bool get supported;

  /// Applies the settings. Returns whether a tray icon is shown (the
  /// desktop may have no tray, e.g. GNOME without the AppIndicator
  /// extension); only then does closing the window hide it.
  Future<bool> apply({
    required bool tray,
    required bool autostart,
    required AppLocalizations l10n,
  });

  void setTooltip(String text);
  void showWindow();

  /// Quits for real (from the tray menu).
  void quit();

  Stream<TrayAction> get actions;

  /// True when the window is shown again, false when hidden in the tray.
  Stream<bool> get visibility;
}

class NoDesktopShell implements DesktopShell {
  const NoDesktopShell();
  @override
  bool get supported => false;
  @override
  Future<bool> apply({
    required bool tray,
    required bool autostart,
    required AppLocalizations l10n,
  }) async => false;
  @override
  void setTooltip(String text) {}
  @override
  void showWindow() {}
  @override
  void quit() {}
  @override
  Stream<TrayAction> get actions => const Stream.empty();
  @override
  Stream<bool> get visibility => const Stream.empty();
}

/// The real one, on nativeapi (tray_manager, window_manager,
/// launch_at_startup).
class NativeDesktopShell implements DesktopShell {
  NativeDesktopShell();

  /// Autostart entry id (registry value / autostart .desktop file).
  static const _autostartId = 'dreg-client';

  /// Passed by the autostart entry when the app should start in the tray;
  /// the runners then don't show the window (windows/runner,
  /// linux/runner).
  static const hiddenArg = '--hidden';

  final _actions = StreamController<TrayAction>.broadcast();
  final _visibility = StreamController<bool>.broadcast();
  tray.TrayIcon? _icon;
  tray.Menu? _menu;
  final _items = <tray.MenuItem>[];
  bool _hideOnClose = false;
  bool _listening = false;
  bool _iconListening = false;
  String? _tooltip;

  win.Window? get _window => win.WindowManager.instance.getCurrent();

  @override
  bool get supported => true;

  @override
  Stream<TrayAction> get actions => _actions.stream;

  @override
  Stream<bool> get visibility => _visibility.stream;

  @override
  Future<bool> apply({
    required bool tray,
    required bool autostart,
    required AppLocalizations l10n,
  }) async {
    _listenToWindow();
    final shown = tray && _showTray(l10n);
    if (!tray) _removeTray();
    _hideOnClose = shown;
    _applyAutostart(autostart, hidden: tray);
    return shown;
  }

  void _listenToWindow() {
    if (_listening) return;
    final window = _window;
    if (window == null) return;
    _listening = true;
    window.addListener((event) {
      switch (event) {
        case win.WindowCloseRequestedEvent(:final request) when _hideOnClose:
          request.cancel();
          window.hide();
          _visibility.add(false);
        case win.WindowFocusedEvent() || win.WindowRestoredEvent():
          _visibility.add(true);
        default:
          break;
      }
    });
  }

  bool _showTray(AppLocalizations l10n) {
    try {
      if (!tray.TrayManager.instance.isSupported()) return false;
      final icon = _icon ??= tray.TrayIcon.create();
      if (icon == null) return false;
      final image = tray.ImageAsset.fromAsset(
        Platform.isWindows
            ? 'assets/tray/tray_icon.ico'
            : 'assets/tray/tray_icon.png',
      );
      if (image != null) icon.icon = image;
      icon.setTooltip(_tooltip ?? l10n.appTitle);
      _buildMenu(icon, l10n);
      if (!_iconListening) {
        _iconListening = true;
        icon.addListener((event) {
          if (event is tray.TrayIconClickedEvent ||
              event is tray.TrayIconDoubleClickedEvent) {
            _actions.add(TrayAction.open);
          }
        });
      }
      return icon.setVisible(true);
    } on Object catch (e) {
      debugPrint('dreg: tray failed: ${e.runtimeType}');
      return false;
    }
  }

  void _buildMenu(tray.TrayIcon icon, AppLocalizations l10n) {
    final menu = tray.Menu.create();
    if (menu == null) return;
    final old = [..._items];
    _items.clear();
    for (final (label, action) in [
      (l10n.trayOpen, TrayAction.open),
      (l10n.syncNow, TrayAction.refresh),
      (null, null),
      (l10n.trayQuit, TrayAction.quit),
    ]) {
      if (label == null || action == null) {
        menu.addSeparator();
        continue;
      }
      final item = tray.MenuItem.createWithLabelAndType(
        label,
        tray.MenuItemType.normal,
      );
      if (item == null) continue;
      item.addListener((event) {
        if (event is tray.MenuItemClickedEvent) _actions.add(action);
      });
      menu.addItem(item);
      _items.add(item);
    }
    icon
      ..setContextMenu(menu)
      ..setContextMenuTrigger(tray.ContextMenuTrigger.rightClicked);
    _menu?.dispose();
    _menu = menu;
    for (final item in old) {
      item.dispose();
    }
  }

  void _removeTray() {
    _icon?.setVisible(false);
  }

  void _applyAutostart(bool enabled, {required bool hidden}) {
    LaunchAtLogin? entry;
    try {
      if (!LaunchAtLogin.isSupported()) return;
      entry = LaunchAtLogin.createWithIdAndDisplayName(
        _autostartId,
        'Digitales Register',
      );
      if (entry == null) return;
      if (enabled) {
        entry.setProgram(
          Platform.resolvedExecutable,
          hidden ? const [hiddenArg] : const [],
        );
        entry.enable();
      } else if (entry.isEnabled) {
        entry.disable();
      }
    } on Object catch (e) {
      debugPrint('dreg: autostart failed: ${e.runtimeType}');
    } finally {
      entry?.dispose();
    }
  }

  @override
  void setTooltip(String text) {
    _tooltip = text;
    _icon?.setTooltip(text);
  }

  @override
  void showWindow() {
    final window = _window;
    if (window == null) return;
    if (window.isMinimized) window.restore();
    window
      ..show()
      ..focus();
    _visibility.add(true);
  }

  @override
  void quit() {
    _hideOnClose = false;
    _icon?.setVisible(false);
    _window?.close();
  }
}

/// Main sets the real one on Windows and Linux.
final desktopShellProvider = Provider<DesktopShell>(
  (_) => const NoDesktopShell(),
);

/// Started by the autostart entry to sit in the tray.
final startHiddenProvider = Provider<bool>((_) => false);
