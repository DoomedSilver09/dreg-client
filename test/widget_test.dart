import 'package:dreg_client/features/auth/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets(
    'first start shows the unofficial notice, then the welcome page',
    (tester) async {
      await pumpApp(tester);

      expect(find.text('Inoffizielle App'), findsOneWidget);
      await tester.tap(find.text('Verstanden'));
      await tester.pumpAndSettle();

      expect(find.text('Inoffizielle App'), findsNothing);
      expect(find.text('Digitales Register'), findsOneWidget);
      expect(find.text('Anmelden'), findsOneWidget);
    },
  );

  testWidgets('notice is not shown again once accepted', (tester) async {
    await pumpApp(tester, prefs: {'settings.noticeAccepted': true});
    expect(find.text('Inoffizielle App'), findsNothing);
  });

  testWidgets('demo login opens the dashboard with the demo user', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
    );
    await tester.tap(find.text('Demo ansehen'));
    await tester.pumpAndSettle();

    expect(container.read(sessionProvider)?.isDemo, isTrue);
    expect(find.text('Lena Muster'), findsOneWidget);
    expect(find.text('Demo-Modus: Alle Daten sind erfunden.'), findsOneWidget);
    // Wide window: the sidebar has the main sections, the rest is on "More".
    expect(find.text('Absenzen'), findsOneWidget);
    expect(find.text('Notenrechner'), findsNothing);
    await tester.tap(find.text('Mehr'));
    await tester.pumpAndSettle();
    expect(find.text('Notenrechner'), findsOneWidget);

    await tester.tap(find.text('Abmelden').first);
    await tester.pumpAndSettle();
    expect(container.read(sessionProvider), isNull);
    expect(find.text('Demo ansehen'), findsOneWidget);
  });

  testWidgets('phone layout uses a bottom bar with "More"', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpApp(tester, prefs: {'settings.noticeAccepted': true});
    await tester.tap(find.text('Demo ansehen'));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.text('Noten'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Noten'), findsOneWidget);

    await tester.tap(find.text('Mehr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absenzen'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Absenzen'), findsOneWidget);
  });

  testWidgets('follows an English system language', (tester) async {
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      systemLocale: const Locale('en', 'US'),
    );
    expect(find.text('Try the demo'), findsOneWidget);
  });

  testWidgets('falls back to German for other system languages', (
    tester,
  ) async {
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      systemLocale: const Locale('fr', 'FR'),
    );
    expect(find.text('Demo ansehen'), findsOneWidget);
  });

  testWidgets('language setting switches the UI to Italian', (tester) async {
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true, 'settings.language': 'it'},
    );
    expect(find.text('Accedi'), findsOneWidget);
    expect(find.text('Prova la demo'), findsOneWidget);
  });
}
