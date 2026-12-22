import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform.dart';
import '../../core/preferences.dart';
import '../../core/theme.dart';

/// Which look the app has; [auto] = the Jordan river on phones, Zion on
/// the computer.
enum DesignChoice { auto, jordan, zion, classic }

/// User-adjustable settings. Immutable; change them via [SettingsController].
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.amoled = false,
    this.languageCode,
    this.updateCheck = true,
    this.noticeAccepted = false,
    this.design = DesignChoice.auto,
    this.accent,
  });

  /// ARGB of the user's accent colour; null keeps the design's own.
  final int? accent;

  static const accents = [
    0xFF0B6E79,
    0xFF1565C0,
    0xFF3949AB,
    0xFF6A1B9A,
    0xFFAD1457,
    0xFFC62828,
    0xFFE65100,
    0xFF8C6A1C,
    0xFF2E7D32,
    0xFF00838F,
    0xFF455A64,
    0xFF5D4037,
  ];

  final DesignChoice design;

  AppDesign get resolvedDesign => switch (design) {
    DesignChoice.auto =>
      AppPlatform.isDesktop ? AppDesign.zion : AppDesign.jordan,
    DesignChoice.jordan => AppDesign.jordan,
    DesignChoice.zion => AppDesign.zion,
    DesignChoice.classic => AppDesign.classic,
  };

  final ThemeMode themeMode;

  /// Pure black backgrounds in the dark theme.
  final bool amoled;

  /// `de`, `it` or `en`; null follows the system language.
  final String? languageCode;

  /// Ask GitHub for a newer release at startup.
  final bool updateCheck;

  /// The one-time "unofficial app" notice was confirmed.
  final bool noticeAccepted;

  static const supportedLanguages = ['de', 'it', 'en'];

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? amoled,
    String? Function()? languageCode,
    bool? updateCheck,
    bool? noticeAccepted,
    DesignChoice? design,
    int? Function()? accent,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    amoled: amoled ?? this.amoled,
    languageCode: languageCode != null ? languageCode() : this.languageCode,
    updateCheck: updateCheck ?? this.updateCheck,
    noticeAccepted: noticeAccepted ?? this.noticeAccepted,
    design: design ?? this.design,
    accent: accent != null ? accent() : this.accent,
  );
}

class SettingsController extends Notifier<AppSettings> {
  static const _kTheme = 'settings.themeMode';
  static const _kAmoled = 'settings.amoled';
  static const _kLanguage = 'settings.language';
  static const _kUpdateCheck = 'settings.updateCheck';
  static const _kNotice = 'settings.noticeAccepted';
  static const _kDesign = 'settings.design';
  static const _kAccent = 'settings.accent';

  @override
  AppSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    final lang = p.getString(_kLanguage);
    return AppSettings(
      themeMode:
          ThemeMode.values.asNameMap()[p.getString(_kTheme)] ??
          ThemeMode.system,
      amoled: p.getBool(_kAmoled) ?? false,
      languageCode: AppSettings.supportedLanguages.contains(lang) ? lang : null,
      updateCheck: p.getBool(_kUpdateCheck) ?? true,
      noticeAccepted: p.getBool(_kNotice) ?? false,
      design:
          DesignChoice.values.asNameMap()[p.getString(_kDesign)] ??
          DesignChoice.auto,
      accent: p.getInt(_kAccent),
    );
  }

  SharedPreferences get _p => ref.read(sharedPreferencesProvider);

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _p.setString(_kTheme, mode.name);
  }

  Future<void> setAmoled(bool value) async {
    state = state.copyWith(amoled: value);
    await _p.setBool(_kAmoled, value);
  }

  /// [code] null = follow the system language.
  Future<void> setLanguage(String? code) async {
    state = state.copyWith(languageCode: () => code);
    if (code == null) {
      await _p.remove(_kLanguage);
    } else {
      await _p.setString(_kLanguage, code);
    }
  }

  Future<void> setUpdateCheck(bool value) async {
    state = state.copyWith(updateCheck: value);
    await _p.setBool(_kUpdateCheck, value);
  }

  Future<void> setDesign(DesignChoice value) async {
    state = state.copyWith(design: value);
    await _p.setString(_kDesign, value.name);
  }

  Future<void> setAccent(int? value) async {
    state = state.copyWith(accent: () => value);
    if (value == null) {
      await _p.remove(_kAccent);
    } else {
      await _p.setInt(_kAccent, value);
    }
  }

  Future<void> acceptNotice() async {
    state = state.copyWith(noticeAccepted: true);
    await _p.setBool(_kNotice, true);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);
