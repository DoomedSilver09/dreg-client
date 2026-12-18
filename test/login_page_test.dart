import 'package:dreg_client/features/auth/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';

void main() {
  late FakeSchool school;

  Future<ProviderContainer> openLogin(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (host) => school,
    );
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> fill(WidgetTester tester, String user, String password) async {
    await tester.enterText(find.byKey(const Key('login.username')), user);
    await tester.enterText(find.byKey(const Key('login.password')), password);
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('pre-fills tfobz and validates the form', (tester) async {
    await openLogin(tester);
    expect(find.text('tfobz'), findsWidgets);
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    expect(find.text('Bitte gib deinen Benutzernamen ein.'), findsOneWidget);
    expect(find.text('Bitte gib dein Passwort ein.'), findsOneWidget);
    expect(school.requests, isEmpty);
  });

  testWidgets('rejects non-HTTPS and foreign hosts', (tester) async {
    await openLogin(tester);
    await tester.enterText(
      find.byKey(const Key('login.school')),
      'http://tfobz.digitalesregister.it',
    );
    await fill(tester, 'lena', 'secret');
    expect(find.text('Nur HTTPS-Adressen sind erlaubt.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('login.school')),
      'example.com',
    );
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nur Adressen unter'), findsOneWidget);
    expect(school.requests, isEmpty);
  });

  testWidgets('wrong password shows the server message', (tester) async {
    await openLogin(tester);
    await fill(tester, 'lena', 'nope');
    expect(find.byKey(const Key('login.error')), findsOneWidget);
    expect(find.text('Benutzername oder Passwort falsch.'), findsOneWidget);
  });

  testWidgets('signs in and opens the dashboard', (tester) async {
    await openLogin(tester);
    await fill(tester, 'lena', 'secret');
    expect(find.widgetWithText(AppBar, 'Übersicht'), findsOneWidget);
    expect(find.text('Lena Muster'), findsOneWidget);
  });

  testWidgets('asks for the two-factor code until it is right', (tester) async {
    await openLogin(tester);
    await fill(tester, 'tfa', 'secret');
    expect(find.text('Zwei-Faktor-Code'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login.twoFactor')), '999');
    await tester.tap(find.widgetWithText(FilledButton, 'Anmelden').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Der Code ist falsch. Versuche es noch einmal.'),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(const Key('login.twoFactor')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Anmelden').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Übersicht'), findsOneWidget);
  });

  testWidgets('teachers get a friendly message and a browser link', (
    tester,
  ) async {
    await openLogin(tester);
    await fill(tester, 'anna', 'secret');
    expect(find.text('Hallo Anna Beispiel!'), findsOneWidget);
    expect(find.text('Im Browser öffnen'), findsOneWidget);
    await tester.tap(find.text('Abmelden'));
    await tester.pumpAndSettle();
    expect(find.text('Demo ansehen'), findsOneWidget);
  });

  testWidgets('expired password asks for a new one', (tester) async {
    await openLogin(tester);
    await fill(tester, 'old', 'secret');
    expect(find.text('Passwort ändern'), findsOneWidget);
    expect(find.textContaining('abgelaufen'), findsOneWidget);
  });

  testWidgets('"demo" as school starts the demo', (tester) async {
    await openLogin(tester);
    await tester.tap(find.widgetWithText(ActionChip, 'Demo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login.username')), findsNothing);
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    expect(find.text('Demo-Modus: Alle Daten sind erfunden.'), findsOneWidget);
  });

  testWidgets('a second account can be added and switched to', (tester) async {
    final container = await openLogin(tester);
    await fill(tester, 'lena', 'secret');

    await tester.tap(find.byKey(const Key('drawer.accounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Konto hinzufügen'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Konto hinzufügen'), findsOneWidget);
    await fill(tester, 'tfa', 'secret');
    await tester.enterText(find.byKey(const Key('login.twoFactor')), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Anmelden').last);
    await tester.pumpAndSettle();

    expect(container.read(savedAccountsProvider), hasLength(2));
    expect(container.read(sessionProvider)?.account.username, 'tfa');

    await tester.tap(find.byKey(const Key('drawer.accounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lena · tfobz'));
    await tester.pumpAndSettle();
    expect(container.read(sessionProvider)?.account.username, 'lena');
  });
}
