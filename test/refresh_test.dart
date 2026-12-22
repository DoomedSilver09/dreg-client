import 'package:dreg_client/features/sync/sync_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'fakes/fake_sink.dart';
import 'helpers.dart';

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> refreshNow(WidgetTester tester) async {
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jetzt aktualisieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
  }

  testWidgets('refresh finds a new test, notifies and marks it', (
    tester,
  ) async {
    wide(tester);
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    final sink = FakeSink();
    await pumpApp(
      tester,
      // No "test tomorrow" reminder: it depends on the real time of day.
      prefs: {'settings.noticeAccepted': true, 'sync.testReminderHour': -1},
      transport: (_) => school,
      notifications: sink,
    );
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'lena');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    expect(sink.permissionRequests, 1, reason: 'asked once after sign-in');

    await refreshNow(tester); // baseline: nothing is news yet
    expect(sink.shown, isEmpty);

    school.extraUpcoming['2026-12-17'] = [
      {
        'id': 777,
        'type': 'gradeGroup',
        'title': 'Test',
        'subtitle': 'Vektoren',
        'label': 'Mathematik',
        'homework': 0,
        'checkable': true,
      },
    ];
    await refreshNow(tester);
    expect(sink.shown.single.title, 'Neue Prüfung in Mathematik');
    expect(sink.shown.single.body, 'Test');

    // Badge on "Benachrichtigungen", marker on the dashboard card.
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsWidgets,
    );
    expect(find.textContaining('Gesehen'), findsOneWidget);

    await tester.tap(find.text('Benachrichtigungen'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'zuerst gesehen \d')), findsOneWidget);
    expect(find.textContaining('Vektoren'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsNothing,
      reason: 'opening the page clears the badge',
    );
  });

  testWidgets('news page shows when grades were entered (demo)', (
    tester,
  ) async {
    wide(tester);
    await pumpApp(tester, prefs: {'settings.noticeAccepted': true});
    await tester.tap(find.text('Demo ansehen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Benachrichtigungen'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'eingetragen \d')), findsWidgets);
    expect(find.text('Neue Nachricht'), findsOneWidget);
    expect(find.textContaining(RegExp(r'gesendet \d')), findsOneWidget);
  });

  testWidgets('settings: interval and category switches', (tester) async {
    wide(tester);
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
    );
    await tester.tap(find.byTooltip('Einstellungen'));
    await tester.pumpAndSettle();
    expect(
      find.text('Alle 2 Minuten, solange die App offen ist'),
      findsOneWidget,
    );

    await tester.tap(find.text('Automatisch aktualisieren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alle 5 Minuten'));
    await tester.pumpAndSettle();
    expect(container.read(syncSettingsProvider).refreshMinutes, 5);

    // Off: the category boxes are disabled.
    await tester.tap(find.text('Benachrichtigungen'));
    await tester.pumpAndSettle();
    expect(container.read(syncSettingsProvider).notify, isFalse);
    final grades = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'Noten und Beobachtungen'),
    );
    expect(grades.onChanged, isNull);
    // No Android here: no background switch.
    expect(find.text('Auch im Hintergrund prüfen'), findsNothing);
  });
}
