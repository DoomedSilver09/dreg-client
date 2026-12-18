import 'dart:io';

import 'package:dreg_client/features/messages/attachments.dart';
import 'package:dreg_client/features/messages/messages_providers.dart';
import 'package:dreg_client/features/profile/profile_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';

class FakeFileActions implements FileActions {
  final opened = <String>[];
  final saved = <String>[];

  @override
  Future<bool> open(File file) async {
    opened.add(file.readAsStringSync().substring(0, 5));
    return true;
  }

  @override
  Future<String?> saveOrShare(File file, String name) async {
    saved.add(name);
    return '/home/user/Downloads/$name';
  }
}

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<(FakeSchool, ProviderContainer)> signIn(
    WidgetTester tester, {
    FakeFileActions? files,
  }) async {
    final school = FakeSchool(clock: () => DateTime(2026, 12, 15, 10));
    final container = await pumpApp(
      tester,
      prefs: {'settings.noticeAccepted': true},
      transport: (_) => school,
      overrides: [
        if (files != null) fileActionsProvider.overrideWithValue(files),
      ],
    );
    await tester.tap(find.text('Anmelden'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('login.username')), 'lena');
    await tester.enterText(find.byKey(const Key('login.password')), 'secret');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pumpAndSettle();
    return (school, container);
  }

  testWidgets('opening a message marks it read; attachments open', (
    tester,
  ) async {
    wide(tester);
    final files = FakeFileActions();
    final (school, container) = await signIn(tester, files: files);
    await tester.tap(find.text('Mitteilungen').first);
    await tester.pumpAndSettle();
    expect(find.text('Lehrausgang Naturmuseum'), findsOneWidget);

    await tester.tap(find.text('Elternsprechtag am 22. Jänner'));
    await tester.pumpAndSettle();
    expect(school.requests, contains('api/message/markAsRead'));
    expect(find.textContaining('der Elternsprechtag findet'), findsOneWidget);
    expect(find.text('Von: Direktion'), findsOneWidget);

    // Download (real file IO) and open.
    await tester.tap(find.text('Elternsprechtag.pdf'));
    await settleFileIo(tester);
    expect(files.opened, ['%PDF-']);
    expect(
      school.requests,
      contains('GET api/message/messageSubmissionDownloadEntry'),
    );

    // Saving uses the downloaded copy: no second download.
    school.requests.clear();
    await tester.tap(find.byTooltip('Speichern oder teilen'));
    await settleFileIo(tester);
    expect(files.saved, ['Elternsprechtag.pdf']);
    expect(school.requests, isEmpty);
    expect(
      find.text('Gespeichert: /home/user/Downloads/Elternsprechtag.pdf'),
      findsOneWidget,
    );

    // Read in the list too.
    expect(container.read(messagesProvider).requireValue.first.unread, isFalse);
  });

  testWidgets('profile: e-mail switch writes to the server', (tester) async {
    wide(tester);
    final (school, container) = await signIn(tester);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('lena.muster@example.org'), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile.emailNotifications')));
    await tester.pumpAndSettle();
    expect(school.requests, contains('api/profile/updateNotificationSettings'));
    expect(
      container.read(profileProvider).requireValue.emailNotifications,
      isFalse,
    );
  });

  testWidgets('absences: statistics and groups (demo)', (tester) async {
    wide(tester);
    await pumpApp(tester, prefs: {'settings.noticeAccepted': true});
    await tester.tap(find.text('Demo ansehen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absenzen'));
    await tester.pumpAndSettle();
    expect(find.text('1,9 %'), findsOneWidget);
    expect(find.text('Noch nicht entschuldigt'), findsOneWidget);
    expect(find.text('1.–6. Stunde'), findsOneWidget);
    expect(find.text('1. Stunde: 10 Min. zu spät'), findsOneWidget);
  });
}

/// Lets real file IO (outside the test's fake clock) finish, step by step.
Future<void> settleFileIo(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
  await tester.pumpAndSettle();
}
