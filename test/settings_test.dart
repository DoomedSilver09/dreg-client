import 'package:dreg_client/app.dart';
import 'package:dreg_client/core/preferences.dart';
import 'package:dreg_client/features/settings/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('defaults', () async {
    final c = await _container({});
    final s = c.read(settingsProvider);
    expect(s.themeMode, ThemeMode.system);
    expect(s.amoled, isFalse);
    expect(s.languageCode, isNull);
    expect(s.updateCheck, isTrue);
    expect(s.noticeAccepted, isFalse);
  });

  test('changes are persisted', () async {
    final c = await _container({});
    final ctrl = c.read(settingsProvider.notifier);
    await ctrl.setThemeMode(ThemeMode.dark);
    await ctrl.setAmoled(true);
    await ctrl.setLanguage('it');
    await ctrl.setUpdateCheck(false);
    await ctrl.acceptNotice();

    final prefs = c.read(sharedPreferencesProvider);
    final reloaded = await _container({
      for (final k in prefs.getKeys()) k: prefs.get(k)!,
    });
    final s = reloaded.read(settingsProvider);
    expect(s.themeMode, ThemeMode.dark);
    expect(s.amoled, isTrue);
    expect(s.languageCode, 'it');
    expect(s.updateCheck, isFalse);
    expect(s.noticeAccepted, isTrue);

    await reloaded.read(settingsProvider.notifier).setLanguage(null);
    expect(reloaded.read(settingsProvider).languageCode, isNull);
  });

  test('unknown stored values fall back to defaults', () async {
    final c = await _container({
      'settings.themeMode': 'sepia',
      'settings.language': 'fr',
    });
    expect(c.read(settingsProvider).themeMode, ThemeMode.system);
    expect(c.read(settingsProvider).languageCode, isNull);
  });

  test('locale resolution prefers the system language, else German', () {
    const supported = [Locale('de'), Locale('en'), Locale('it')];
    expect(
      resolveLocale([const Locale('it', 'IT')], supported),
      const Locale('it'),
    );
    expect(
      resolveLocale([const Locale('fr'), const Locale('en')], supported),
      const Locale('en'),
    );
    expect(resolveLocale([const Locale('fr')], supported), const Locale('de'));
    expect(resolveLocale(null, supported), const Locale('de'));
  });
}
