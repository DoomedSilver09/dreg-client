import 'dart:convert';

import 'package:dreg_client/core/api/fixture_transport.dart';
import 'package:dreg_client/features/messages/message_compose.dart';
import 'package:dreg_client/features/messages/messages_models.dart';
import 'package:dreg_client/features/messages/messages_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_school.dart';
import 'helpers.dart';

class _Recording extends FixtureTransport {
  _Recording() : super(loadFixture);

  final sent = <(String, Map<String, Object?>)>[];
  Object? answer = {'success': true};

  @override
  Future<Object?> post(
    String path, [
    Map<String, Object?> body = const {},
  ]) async {
    sent.add((path, body));
    return answer;
  }
}

void main() {
  test('names, details and text like the website', () {
    expect(
      recipientName({'name': 'Rossi Maria (Lehrperson)'}),
      'Rossi Maria (Lehrperson)',
    );
    expect(
      recipientName({'firstName': 'Maria', 'lastName': 'Rossi'}),
      'Rossi Maria',
    );
    expect(recipientName({'id': 5}), '#5');

    final d = RecipientDetails.fromJson({
      'recipientsNumber': 2,
      'recipientsDetails': [
        {
          'id': 7,
          'type': 'class',
          'details': [
            {'id': 1, 'name': 'A', 'selected': true, 'disabled': true},
            {'id': 2, 'name': 'B', 'selected': false},
          ],
        },
      ],
    });
    expect((d.total, d.selected), (2, 1));
    expect(d.people.first['disabled'], false);
    d.selectAll(true);
    expect(d.selected, 2);
    expect(RecipientDetails.fromJson('nonsense').total, 0);

    final text = deltaText(
      'Hallo',
      quoteHeading: 'Antwort auf:',
      quote: deltaOps(
        jsonEncode({
          'ops': [
            {'insert': 'Original\n'},
          ],
        }),
      ),
    );
    final ops = (jsonDecode(text) as Map)['ops'] as List;
    expect(ops.first, {'insert': 'Hallo\n'});
    expect(ops.last, {
      'insert': 'Original\n',
      'attributes': {'italic': true},
    });
  });

  test('folders follow the website labels', () async {
    final all = Message.listFromJson(await loadJsonFixture('messages.json'));
    final m = all.firstWhere((m) => m.id == 301);
    expect(m.labels['incoming'], true);
    expect(inBox(m, MessageBox.inbox), true);
    expect(inBox(m.withArchived(true), MessageBox.inbox), false);
    expect(inBox(m.withArchived(true), MessageBox.archived), true);
    expect(messagesIn(MessageBox.all, all, '').length, 4);
  });

  test('sendMessage carries what the website sends', () async {
    final t = _Recording();
    final details = RecipientDetails.fromJson({
      'recipientsNumber': 1,
      'recipientsDetails': [
        {
          'id': 41,
          'type': 'teacher',
          'details': [
            {'id': 41, 'selected': true},
          ],
        },
      ],
    });
    await ComposeApi(t).send(
      recipients: details,
      subject: 'Frage',
      text: deltaText('Hallo'),
      type: {'typeId': 3, 'responseRequired': true, 'signatureRequired': false},
      permission: {'id': 1},
      submissions: [
        {'kind': 'forwarded', 'sourceMessageId': 9, 'sourceSubmissionId': 4},
      ],
    );
    final (path, body) = t.sent.single;
    expect(path, 'api/message/sendMessage');
    expect(body['recipientsDetails'], details.groups);
    final message = body['message']! as Map;
    expect(message['subject'], 'Frage');
    expect(message['responseType'], 3);
    expect(message['responseRequired'], true);
    expect(message['signatureRequired'], false);
    expect(message['permission'], 1);
    expect(jsonDecode(message['text']! as String), {
      'ops': [
        {'insert': 'Hallo\n'},
      ],
    });
    t.answer = {'success': false, 'error': 'no_permission'};
    await expectLater(
      ComposeApi(t).send(
        recipients: details,
        subject: 'x',
        text: 'x',
        type: const {},
        permission: const {},
      ),
      throwsA(
        isA<SendRefused>().having((e) => e.code, 'code', 'no_permission'),
      ),
    );
  });

  testWidgets('write and send a new message, step by step', (tester) async {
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
    await tester.tap(find.text('Mitteilungen').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('messages.new')));
    await tester.pumpAndSettle();
    expect(find.text('Empfänger wählen'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('compose.next')))
          .onPressed,
      isNull,
    );

    school.requests.clear();
    await tester.enterText(find.byKey(const Key('compose.search')), 'r');
    await tester.pump(const Duration(milliseconds: 500));
    expect(school.requests, isEmpty); // one letter: no search
    await tester.enterText(find.byKey(const Key('compose.search')), 'ross');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(school.requests, ['api/message/getRecipients']);
    await tester.tap(find.byKey(const Key('compose.add.teacher.41')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('compose.next')));
    await tester.pumpAndSettle();

    expect(find.text('Mitteilung schreiben'), findsOneWidget);
    expect(school.requests, contains('api/message/getRecipientsDetails'));
    expect(find.text('DETAILAUSWAHL EMPFÄNGER (1/1)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('compose.subject')), 'Frage');
    await tester.enterText(find.byKey(const Key('compose.text')), 'Hallo!');
    await tester.pumpAndSettle();
    expect(school.requests, isNot(contains('api/message/sendMessage')));

    await tester.ensureVisible(find.byKey(const Key('compose.send')));
    await tester.tap(find.byKey(const Key('compose.send')));
    await tester.pumpAndSettle();
    expect(find.text('An 1 Empfänger senden?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('compose.confirm')));
    await tester.pumpAndSettle();
    expect(school.requests, contains('api/message/sendMessage'));
    expect(find.text('Mitteilung gesendet'), findsOneWidget);
    expect(find.text('Empfänger wählen'), findsNothing);
  });
}
