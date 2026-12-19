import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/preferences.dart';

/// Windows and Linux: keep running in the tray, start on login.
class DesktopSettings {
  const DesktopSettings({this.tray = false, this.autostart = false});

  /// Closing the window hides it; the app keeps checking in the tray.
  final bool tray;

  /// Start when the user signs in to the computer (hidden if [tray]).
  final bool autostart;

  DesktopSettings copyWith({bool? tray, bool? autostart}) => DesktopSettings(
    tray: tray ?? this.tray,
    autostart: autostart ?? this.autostart,
  );
}

class DesktopSettingsController extends Notifier<DesktopSettings> {
  static const _tray = 'desktop.tray';
  static const _autostart = 'desktop.autostart';

  @override
  DesktopSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return DesktopSettings(
      tray: prefs.getBool(_tray) ?? false,
      autostart: prefs.getBool(_autostart) ?? false,
    );
  }

  Future<void> setTray(bool value) async {
    state = state.copyWith(tray: value);
    await ref.read(sharedPreferencesProvider).setBool(_tray, value);
  }

  Future<void> setAutostart(bool value) async {
    state = state.copyWith(autostart: value);
    await ref.read(sharedPreferencesProvider).setBool(_autostart, value);
  }
}

final desktopSettingsProvider =
    NotifierProvider<DesktopSettingsController, DesktopSettings>(
      DesktopSettingsController.new,
    );
