import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';

void main() {
  testWidgets('simulated grades change the averages and are never sent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => school,
    );
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'lena');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Noten').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Mathematik'));
    await tester.pumpAndSettle();
    expect(find.text('Notenverlauf'), findsOneWidget); // chart
    await tester.tap(find.byTooltip('Notenrechner'));
    await tester.pumpAndSettle();
    expect(find.text('Notenrechner · Mathematik'), findsOneWidget);
    expect(find.text('6,10'), findsOneWidget); // 5½, 6+, 7 (50 %)

    // Target defaults to the next quarter above the average.
    expect(find.text('Ziel: Ø 6,25'), findsOneWidget);
    expect(
      find.text(
        'Bei der nächsten Note (100 %) brauchst du mindestens eine 7-.',
      ),
      findsOneWidget,
    );

    final before = [...school.requests];
    await tester.tap(find.byKey(const Key('calculator.add'))); // an 8
    await tester.pumpAndSettle();
    expect(find.text('Simuliert'), findsWidgets);
    expect(
      tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byKey(const Key('calculator.withSimulated')),
                  matching: find.byType(Text),
                )
                .first,
          )
          .data,
      '6,64',
    );
    expect(school.requests, before, reason: 'simulations stay on the device');

    // The grades overview marks the simulated average.
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Mit simulierten Noten'), findsOneWidget);
    expect(find.text('6,64'), findsOneWidget);

    // Remove it again from the calculator.
    await tester.tap(find.widgetWithText(ListTile, 'Mathematik'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notenrechner'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Simulierte Noten löschen'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calculator.withSimulated')), findsNothing);
  });

  testWidgets('calculator start page lists the subjects (demo)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, prefs: {'settings.noticeAccepted': true});
    await tester.tap(find.text('Demo ansehen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notenrechner'));
    await tester.pumpAndSettle();
    expect(find.text('Gesamtdurchschnitt'), findsOneWidget);
    expect(find.text('Informatik'), findsOneWidget);
    expect(find.text('2 Noten'), findsWidgets);
    await tester.tap(find.text('Informatik'));
    await tester.pumpAndSettle();
    expect(find.text('Notenrechner · Informatik'), findsOneWidget);
  });
}
