import 'package:dreg_client/app.dart';

import 'dart:io';

import 'package:dreg_client/core/api/api_transport.dart';
import 'package:dreg_client/core/db/cache_db.dart';
import 'package:dreg_client/core/db/offline_data.dart';
import 'package:dreg_client/core/preferences.dart';
import 'package:dreg_client/core/riverpod.dart';
import 'package:dreg_client/features/auth/accounts.dart';
import 'package:dreg_client/features/sync/sync_controller.dart';
import 'package:dreg_client/features/sync/system_notifications.dart';
import 'package:dreg_client/features/auth/session.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Locale;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_sink.dart';
import 'fixture_loader.dart';

export 'fixture_loader.dart';

/// Starts the whole app with in-memory preferences and a German system
/// locale (the app's default language) unless [systemLocale] says otherwise.
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  Locale systemLocale = const Locale('de', 'IT'),
  SecretStore? secrets,
  ApiTransport Function(String host)? transport,
  NotificationSink? notifications,
  CacheDb? cache,
  List<Override> overrides = const [],
}) async {
  tester.platformDispatcher.localesTestValue = [systemLocale];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  SharedPreferences.setMockInitialValues(prefs);
  final sharedPrefs = await SharedPreferences.getInstance();
  final db = cache ?? memoryCacheDb();
  if (cache == null) addTearDown(db.close);
  final files = Directory.systemTemp.createTempSync('dreg_test_');
  addTearDown(() => files.deleteSync(recursive: true));
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sharedPrefs),
      fixtureLoaderProvider.overrideWithValue(loadFixture),
      secretStoreProvider.overrideWithValue(secrets ?? MemorySecretStore()),
      notificationSinkProvider.overrideWithValue(notifications ?? FakeSink()),
      cacheDbProvider.overrideWithValue(db),
      attachmentsRootProvider.overrideWithValue(() async => files),
      ...overrides,
      if (transport != null)
        transportFactoryProvider.overrideWithValue(transport),
    ],
    retry: noAutomaticRetry,
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const DregApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

/// An offline copy that lives in memory only.
CacheDb memoryCacheDb() => CacheDb(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

/// Opens a section that lives on the "More" page (sidebar or bottom bar).
Future<void> openFromMore(WidgetTester tester, String label) async {
  await tester.tap(find.text('Mehr').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}
