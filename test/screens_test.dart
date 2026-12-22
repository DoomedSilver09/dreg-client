import 'package:dreg_client/core/api/fixture_transport.dart';
import 'package:dreg_client/core/school_host.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Demo data with a fixed "today": Tuesday 2026-12-15.
FixtureTransport demoTransport(String host) {
  assert(SchoolHost.isDemo(host));
  return FixtureTransport(loadFixture, clock: () => DateTime(2026, 12, 15, 10));
}

Future<void> startDemo(
  WidgetTester tester, {
  Size size = const Size(1200, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    prefs: {'settings.noticeAccepted': true},
    transport: demoTransport,
  );
  await tester.tap(find.text('Demo ansehen'));
  await tester.pumpAndSettle();
}

void main() {
  group('dashboard', () {
    testWidgets('lists upcoming items, past on request', (tester) async {
      await startDemo(tester);
      expect(
        find.text('Lineare Funktionen und Gleichungssysteme'),
        findsNothing,
      ); // subtitle is shown with the subject
      expect(find.text('Schularbeit'), findsWidgets);
      expect(find.text('Bücher für die Bibliothek mitnehmen'), findsOneWidget);
      // Monday's homework is in the past.
      expect(find.textContaining('Arbeitsblatt Seite 12'), findsNothing);

      await tester.tap(find.text('Vergangen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Arbeitsblatt Seite 12'), findsOneWidget);
    });

    testWidgets('ticks items off', (tester) async {
      await startDemo(tester);
      final tile = find.ancestor(
        of: find.text('Bücher für die Bibliothek mitnehmen'),
        matching: find.byType(ListTile),
      );
      final box = find.descendant(of: tile, matching: find.byType(Checkbox));
      expect(tester.widget<Checkbox>(box).value, isFalse);
      await tester.tap(box);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(box).value, isTrue);
    });

    testWidgets('deletes own reminders after confirming', (tester) async {
      await startDemo(tester);
      final tile = find.ancestor(
        of: find.text('Bücher für die Bibliothek mitnehmen'),
        matching: find.byType(ListTile),
      );
      await tester.tap(
        find.descendant(of: tile, matching: find.byTooltip('Löschen')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Erinnerung löschen?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Bücher für die Bibliothek mitnehmen'), findsNothing);
    });

    testWidgets('adds a reminder', (tester) async {
      await startDemo(tester);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Turnsachen mitnehmen');
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Turnsachen mitnehmen'), findsOneWidget);
    });
  });

  group('grades', () {
    testWidgets('subjects with averages, detail with cancelled grade', (
      tester,
    ) async {
      await startDemo(tester);
      await tester.tap(find.text('Noten').first);
      await tester.pumpAndSettle();

      expect(find.text('Gesamtdurchschnitt'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Mathematik'), findsOneWidget);
      // Maths: (5.5 + 6.25 + 7 * 0.5) / 2.5 = 6.10
      expect(find.text('6,10'), findsOneWidget);
      // Religion, below the new insights card.
      final list = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('Noch keine Noten'),
        300,
        scrollable: list.last,
      );
      expect(find.text('Noch keine Noten'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.widgetWithText(ListTile, 'Mathematik'),
        -300,
        scrollable: list.last,
      );
      await tester.tap(find.widgetWithText(ListTile, 'Mathematik'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Mathematik'), findsOneWidget);
      expect(find.text('Test (annulliert)'), findsOneWidget);
      expect(find.textContaining('Gestrichen'), findsOneWidget);
      expect(find.text('Plus'), findsOneWidget);

      await tester.tap(find.text('Funktionen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Thomas Probe'), findsOneWidget);
    });

    testWidgets('second semester has no grades yet', (tester) async {
      await startDemo(tester);
      await tester.tap(find.text('Noten').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('2. Semester'));
      await tester.pumpAndSettle();
      expect(find.text('Noch keine Noten'), findsNWidgets(9));
      expect(find.text('Noch keine Fächer mit Noten'), findsOneWidget);
    });
  });

  group('calendar', () {
    testWidgets('week grid on wide windows, swipe to the next week', (
      tester,
    ) async {
      await startDemo(tester);
      await tester.tap(find.text('Kalender').first);
      await tester.pumpAndSettle();
      expect(find.text('Systeme und Netze'), findsWidgets);
      expect(find.text('1.–2.  07:50'), findsWidgets); // double lessons

      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Aktuelle Woche'), findsOneWidget);
      expect(find.text('Systeme und Netze'), findsWidgets);
      await tester.tap(find.byTooltip('Aktuelle Woche'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Aktuelle Woche'), findsNothing);
    });

    testWidgets('day list on phones, lesson details', (tester) async {
      await startDemo(tester, size: const Size(400, 900));
      await tester.tap(find.text('Kalender'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mathematik').first);
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
      expect(
        inSheet(find.text('Wiederholung lineare Funktionen')),
        findsOneWidget,
      );
      expect(inSheet(find.textContaining('Thomas Probe')), findsOneWidget);
    });
  });
}
