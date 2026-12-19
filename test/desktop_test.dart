import 'dart:async';

import 'package:dreg_client/features/desktop/desktop_shell.dart';
import 'package:dreg_client/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';

class FakeDesktopShell implements DesktopShell {
  FakeDesktopShell({this.hasTray = true});

  final bool hasTray;
  final applied = <({bool tray, bool autostart})>[];
  final tooltips = <String>[];
  var shown = 0;
  var quits = 0;
  final actionsController = StreamController<TrayAction>.broadcast();

  @override
  bool get supported => true;

  @override
  Future<bool> apply({
    required bool tray,
    required bool autostart,
    required AppLocalizations l10n,
  }) async {
    applied.add((tray: tray, autostart: autostart));
    return tray && hasTray;
  }

  @override
  void setTooltip(String text) => tooltips.add(text);
  @override
  void showWindow() => shown++;
  @override
  void quit() => quits++;
  @override
  Stream<TrayAction> get actions => actionsController.stream;
  @override
  Stream<bool> get visibility => const Stream.empty();
}

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('settings switches apply tray and autostart', (tester) async {
    wide(tester);
    final shell = FakeDesktopShell();
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      overrides: [desktopShellProvider.overrideWithValue(shell)],
    );
    expect(shell.applied.first, (tray: false, autostart: false));
    await tester.tap(find.text('Demo ansehen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('desktop.tray')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('desktop.tray')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('desktop.autostart')));
    await tester.pumpAndSettle();
    expect(shell.applied.last, (tray: true, autostart: true));
    expect(container.read(desktopShellProvider), same(shell));
  });

  testWidgets('tray menu: open, refresh and quit', (tester) async {
    wide(tester);
    final shell = FakeDesktopShell();
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true, 'desktop.tray': true},
      transport: (_) => school,
      overrides: [desktopShellProvider.overrideWithValue(shell)],
    );
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'lena');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();

    shell.actionsController.add(TrayAction.open);
    await tester.pump();
    expect(shell.shown, 1);

    school.requests.clear();
    shell.actionsController.add(TrayAction.refresh);
    await tester.pumpAndSettle();
    expect(school.requests, contains('api/notification/unread'));

    shell.actionsController.add(TrayAction.quit);
    await tester.pump();
    expect(shell.quits, 1);
  });

  testWidgets('started hidden without a tray: the window is shown', (
    tester,
  ) async {
    final shell = FakeDesktopShell(hasTray: false);
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true, 'desktop.tray': true},
      overrides: [
        desktopShellProvider.overrideWithValue(shell),
        startHiddenProvider.overrideWithValue(true),
      ],
    );
    await tester.pumpAndSettle();
    expect(shell.shown, 1);
  });

  testWidgets('started hidden with a tray: stays hidden', (tester) async {
    final shell = FakeDesktopShell();
    await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true, 'desktop.tray': true},
      overrides: [
        desktopShellProvider.overrideWithValue(shell),
        startHiddenProvider.overrideWithValue(true),
      ],
    );
    await tester.pumpAndSettle();
    expect(shell.shown, 0);
    expect(shell.applied.single.tray, isTrue);
  });
}
