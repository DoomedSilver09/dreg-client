import 'package:dreg_client/app.dart';
import 'package:dreg_client/core/preferences.dart';
import 'package:dreg_client/features/auth/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Locale;
import 'package:shared_preferences/shared_preferences.dart';

import 'fixture_loader.dart';

export 'fixture_loader.dart';

/// Starts the whole app with in-memory preferences and a German system
/// locale (the app's default language) unless [systemLocale] says otherwise.
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Locale systemLocale = const Locale('de', 'IT'),
}) async {
  tester.platformDispatcher.localesTestValue = [systemLocale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  SharedPreferences.setMockInitialValues(prefs);
  final sharedPrefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sharedPrefs),
      fixtureLoaderProvider.overrideWithValue(loadFixture),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const DregApp()),
  );
  await tester.pumpAndSettle();
  return container;
}
