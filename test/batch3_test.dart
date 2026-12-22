import 'package:dreg_client/core/api/fixture_transport.dart';
import 'package:dreg_client/features/dashboard/countdowns.dart';
import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:dreg_client/features/dashboard/dashboard_page.dart';
import 'package:dreg_client/features/messages/messages_models.dart';
import 'package:dreg_client/features/messages/messages_page.dart';
import 'package:dreg_client/features/messages/messages_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

DashboardItem _item(int id) =>
    DashboardItem(id: id, type: DashboardItemType.gradeGroup, title: 'Test');

void main() {
  test('grades close on the date the user set', () {
    final now = DateTime(2026, 12, 22);
    expect(SchoolYear.of(now).nextDeadline(now).date, DateTime(2027, 1, 31));
    final custom = SchoolYear.of(now, close: (DateTime(2027, 1, 20), null));
    expect(custom.nextDeadline(now).date, DateTime(2027, 1, 20));
    expect(custom.nextDeadline(now).days, 29);
    // After it, semester 2 counts towards the end of the year.
    final feb = DateTime(2027, 1, 25);
    expect(custom.nextDeadline(feb).semester, 2);
    // A date from another school year is ignored.
    final stale = SchoolYear.of(now, close: (DateTime(2025, 1, 20), null));
    expect(stale.nextDeadline(now).date, DateTime(2027, 1, 31));
  });

  test('every school day until the end, with entries kept', () {
    final now = DateTime(2026, 12, 23, 10); // Wednesday
    final days = withEmptyDays(
      [
        DashboardDay(date: DateTime(2026, 12, 24), items: [_item(1)]),
        // A Saturday with an entry stays; empty weekends do not.
        DashboardDay(date: DateTime(2026, 12, 26), items: [_item(2)]),
        DashboardDay(date: DateTime(2027, 1, 20), items: [_item(3)]),
      ],
      now,
      DateTime(2027, 1, 5),
    );
    expect(days.first.date, DateTime(2026, 12, 23));
    expect(days.map((d) => d.date.day).take(5), [23, 24, 25, 26, 28]);
    expect(days.where((d) => d.items.isNotEmpty).length, 3);
    expect(days.last.date, DateTime(2027, 1, 20));
    expect(days.any((d) => d.date == DateTime(2026, 12, 27)), isFalse);
  });

  test('message tabs and search', () async {
    final all = Message.listFromJson(await loadJsonFixture('messages.json'));
    expect(messagesIn(MessageBox.inbox, all, '').map((m) => m.id), [301, 300]);
    expect(messagesIn(MessageBox.sent, all, '').map((m) => m.id), [302]);
    expect(messagesIn(MessageBox.archived, all, '').map((m) => m.id), [299]);
    expect(messagesIn(MessageBox.inbox, all, 'naturMUSEUM').map((m) => m.id), [
      300,
    ]);
    expect(messagesIn(MessageBox.sent, all, 'rossi').single.id, 302);
  });

  test('archive and reply send what the website sends', () async {
    final sent = <(String, Map<String, Object?>)>[];
    final t = _Recording(sent);
    await MessagesApi(t).setArchived(301, true);
    await MessagesApi(t).setArchived(301, false);
    await MessagesApi(t).reply(301, 'Ja, ich komme.');
    expect(sent.map((r) => r.$1), [
      'api/message/archiveMessage',
      'api/message/archiveMessage',
      'api/message/reply',
    ]);
    expect(sent[0].$2, {'messageId': 301, 'archiveType': 1});
    expect(sent[1].$2, {'messageId': 301, 'archiveType': 2});
    expect(sent[2].$2, {
      'messageId': 301,
      'response': {'response': 'Ja, ich komme.'},
    });
    t.answer = {'error': 'Nicht erlaubt'};
    await expectLater(MessagesApi(t).reply(301, 'x'), throwsException);
  });
}

class _Recording extends FixtureTransport {
  _Recording(this.sent) : super(loadFixture);

  final List<(String, Map<String, Object?>)> sent;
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
