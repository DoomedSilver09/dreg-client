import 'package:dreg_client/core/account_key.dart';
import 'package:dreg_client/core/db/offline_data.dart';
import 'package:dreg_client/features/auth/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> signIn(WidgetTester tester) async {
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'lena');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
  }

  Future<void> refreshInSettings(WidgetTester tester) async {
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jetzt aktualisieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
  }

  testWidgets('offline banner while the server is unreachable', (tester) async {
    wide(tester);
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => school,
    );
    await signIn(tester);
    final banner = find.byKey(const Key('offline.banner'));
    expect(banner, findsNothing);

    school.offline = true;
    await refreshInSettings(tester);
    expect(banner, findsOneWidget);
    expect(
      find.descendant(
        of: banner,
        matching: find.textContaining('zuletzt synchronisiert'),
      ),
      findsOneWidget,
    );
    // The dashboard keeps showing its data.
    expect(find.text('Übersicht'), findsWidgets);
    expect(find.byType(Card), findsWidgets);

    school.offline = false;
    await tester.tap(
      find.descendant(of: banner, matching: find.text('Erneut versuchen')),
    );
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
  });

  testWidgets('settings: delete saved data now', (tester) async {
    wide(tester);
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => school,
    );
    await signIn(tester);
    final db = container.read(cacheDbProvider)!;
    final key = accountKey(container.read(sessionProvider)!.account.id);
    expect(await db.lastFetched(key), isNotNull);

    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Gespeicherte Daten jetzt löschen'),
      200,
    );
    await tester.tap(find.text('Gespeicherte Daten jetzt löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    // Deleting the attachment folder is real file IO.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gespeicherte Daten gelöscht'), findsOneWidget);
    expect(await db.lastFetched(key), isNull);
  });

  testWidgets('pages never opened still work offline after a sync', (
    tester,
  ) async {
    wide(tester);
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => school,
    );
    await signIn(tester);
    await refreshInSettings(tester);
    expect(
      school.requests.where((r) => r == 'api/student/dashboard/absences'),
      hasLength(1),
    );
    // Saved at most every 6 hours.
    await refreshInSettings(tester);
    expect(
      school.requests.where((r) => r == 'api/student/dashboard/absences'),
      hasLength(1),
    );

    school.offline = true;
    await tester.tap(find.text('Absenzen'));
    await tester.pumpAndSettle();
    expect(find.text('1,9 %'), findsOneWidget);
    await tester.tap(find.text('Mitteilungen').first);
    await tester.pumpAndSettle();
    expect(find.text('Lehrausgang Naturmuseum'), findsOneWidget);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('lena.muster@example.org'), findsOneWidget);
  });
}
