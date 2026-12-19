import 'package:dreg_client/features/auth/account_look.dart';
import 'package:dreg_client/features/auth/session.dart';
import 'package:dreg_client/features/shell/page_scaffold.dart';
import 'package:dreg_client/features/sync/sync_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'fakes/fake_sink.dart';
import 'helpers.dart';

void main() {
  Future<ProviderContainer> twoAccounts(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => FakeSchool(clock: () => DateTime(2026, 12, 15, 10)),
    );
    Future<void> signIn(String user) async {
      await tester.enterText(find.byKey(const Key('login.username')), user);
      await tester.enterText(find.byKey(const Key('login.password')), 'secret');
      await tester.tap(find.byKey(const Key('login.submit')));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await signIn('lena');
    expect(find.byKey(const Key('appbar.account')), findsNothing);

    await tester.tap(find.byKey(const Key('drawer.accounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Konto hinzufügen'));
    await tester.pumpAndSettle();
    await signIn('max');
    return container;
  }

  testWidgets('nickname and colour; the app bar shows whose data it is', (
    tester,
  ) async {
    final container = await twoAccounts(tester);
    expect(container.read(sessionProvider)?.account.username, 'max');
    expect(find.byKey(const Key('appbar.account')), findsWidgets);

    await tester.tap(find.byKey(const Key('appbar.account')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account.edit.max')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('account.nickname')), 'Max');
    await tester.tap(find.byKey(const Key('account.color.4')));
    await tester.tap(find.byKey(const Key('account.save')));
    await tester.pumpAndSettle();

    final max = container.read(currentAccountProvider)!;
    expect((max.nickname, max.color), ('Max', 4));
    // The switcher lists the nickname.
    expect(find.widgetWithText(ListTile, 'Max'), findsOneWidget);

    Navigator.of(tester.element(find.text('Konten'))).pop();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('drawer.accounts')),
        matching: find.text('Max'),
      ),
      findsOneWidget,
    );

    // Signing in to it again keeps nickname and colour.
    await tester.tap(find.byKey(const Key('drawer.accounts')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Konto hinzufügen'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'max');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    final again = container
        .read(savedAccountsProvider)
        .firstWhere((a) => a.username == 'max');
    expect((again.nickname, again.color), ('Max', 4));
  });

  testWidgets('while open, the other account is checked too', (tester) async {
    final sink = FakeSink();
    final schools = <FakeSchool>[];
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      notifications: sink,
      transport: (_) {
        final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
        schools.add(school);
        return school;
      },
    );
    for (final user in ['lena', 'max']) {
      if (user == 'lena') {
        await tester.tap(find.text('Anmelden'));
      } else {
        await tester.tap(find.byKey(const Key('drawer.accounts')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Konto hinzufügen'));
      }
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('login.username')), user);
      await tester.enterText(find.byKey(const Key('login.password')), 'secret');
      await tester.tap(find.byKey(const Key('login.submit')));
      await tester.pumpAndSettle();
    }
    expect(container.read(sessionProvider)?.account.username, 'max');
    schools.clear();
    await container.read(syncControllerProvider.notifier).syncNow();
    await tester.pumpAndSettle();
    // lena, on a connection of its own, signed out again afterwards.
    final other = schools.where((s) => s.requests.contains('api/auth/login'));
    expect(other, hasLength(1));
    expect(other.single.requests, contains('GET logout'));
    expect(other.single.requests, contains('api/notification/unread'));

    // Not again within 15 minutes.
    schools.clear();
    await container.read(syncControllerProvider.notifier).syncNow();
    await tester.pumpAndSettle();
    expect(
      schools.where((s) => s.requests.contains('api/auth/login')),
      isEmpty,
    );
  });

  testWidgets('a notification about the other account switches to it', (
    tester,
  ) async {
    final container = await twoAccounts(tester);
    final lena = container
        .read(savedAccountsProvider)
        .firstWhere((a) => a.username == 'lena');
    final element = tester.element(find.byType(PageScaffold).first);
    await openRouteForAccount(
      element,
      element as WidgetRef,
      Uri(path: '/messages', queryParameters: {'account': lena.id}).toString(),
    );
    await tester.pumpAndSettle();
    expect(container.read(sessionProvider)?.account.username, 'lena');
    final router = GoRouter.of(tester.element(find.byType(PageScaffold).first));
    expect(router.state.uri.toString(), '/messages');
  });
}
