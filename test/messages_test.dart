import 'dart:convert';

import 'package:dreg_client/features/messages/messages_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

String delta(List<Map<String, Object?>> ops) => jsonEncode({'ops': ops});

void main() {
  test('parses the messages fixture', () async {
    final list = Message.listFromJson(await loadJsonFixture('messages.json'));
    expect(list.map((m) => m.id), [301, 300, 302, 299]); // newest first
    final byId = {for (final m in list) m.id: m};
    expect(
      (byId[301]!.canReply, byId[301]!.outgoing, byId[301]!.archived),
      (true, false, false),
    );
    // No labels at all: an incoming message that cannot be archived.
    expect((byId[300]!.outgoing, byId[300]!.canArchive), (false, false));
    expect((byId[302]!.outgoing, byId[299]!.archived), (true, true));
    final m = list.first;
    expect(m.subject, 'Elternsprechtag am 22. Jänner');
    expect(m.from, 'Direktion');
    expect(m.recipients, '4AI');
    expect(m.unread, isTrue);
    expect(m.sentAt, DateTime(2026, 1, 9, 10, 15));
    expect(m.plainText, startsWith('Liebe Eltern'));
    expect(m.attachments.single.name, 'Elternsprechtag.pdf');
    expect(m.attachments.single.messageId, 301);
    expect(list.last.unread, isFalse);
    expect(m.markedRead(DateTime(2026)).unread, isFalse);
  });

  group('message text (Quill delta)', () {
    test('inline formats, lists, headings', () {
      final lines = parseMessageText(
        delta([
          {'insert': 'Titel'},
          {
            'insert': '\n',
            'attributes': {'header': 2},
          },
          {'insert': 'Hallo '},
          {
            'insert': 'Welt',
            'attributes': {'bold': true, 'italic': true},
          },
          {'insert': '\nEins'},
          {
            'insert': '\n',
            'attributes': {'list': 'bullet'},
          },
          {'insert': 'A'},
          {
            'insert': '\n',
            'attributes': {'list': 'ordered'},
          },
          {
            'insert': 'Link',
            'attributes': {'link': 'https://example.org'},
          },
          {'insert': '\n\n\n'},
        ]),
      );
      expect(lines.map((l) => l.kind), [
        LineKind.heading,
        LineKind.text,
        LineKind.bullet,
        LineKind.ordered,
        LineKind.text,
      ]);
      expect(lines[1].plain, 'Hallo Welt');
      expect(lines[1].runs.last.bold, isTrue);
      expect(lines[1].runs.last.italic, isTrue);
      expect(lines.last.runs.single.link, 'https://example.org');
    });

    test('only web links are clickable', () {
      final lines = parseMessageText(
        delta([
          {
            'insert': 'x',
            'attributes': {'link': 'javascript:alert(1)'},
          },
          {
            'insert': 'y',
            'attributes': {'link': 'file:///etc/passwd'},
          },
        ]),
      );
      expect(lines.single.runs.map((r) => r.link), [null, null]);
    });

    test('plain text, images and garbage degrade gracefully', () {
      expect(parseMessageText('Nur Text\nZweite Zeile').map((l) => l.plain), [
        'Nur Text',
        'Zweite Zeile',
      ]);
      expect(
        parseMessageText(
          delta([
            {
              'insert': {'image': 'x.png'},
            },
            {'insert': 'ok\n'},
          ]),
        ).single.plain,
        'ok',
      );
      expect(parseMessageText(null), isEmpty);
      expect(parseMessageText('{"ops": 5}').single.plain, '{"ops": 5}');
    });
  });

  test('broken messages never crash', () {
    final list = Message.listFromJson([
      {'subject': 'no id'},
      {
        'id': 1,
        'text': 7,
        'submissions': [
          {'type': 'link', 'id': 3},
          {'type': 'file', 'id': 4, 'isDownloadable': false},
          {'type': 'file', 'id': 5},
        ],
      },
      'junk',
    ]);
    expect(list.single.id, 1);
    expect(list.single.subject, '');
    expect(list.single.attachments.single.id, 5);
  });

  test('file names from the server are made safe', () {
    expect(safeFileName('../../etc/passwd'), '__.._etc_passwd');
    expect(safeFileName('a&b|c.pdf'), 'a_b_c.pdf');
    expect(safeFileName('Übersicht (1).pdf'), 'Übersicht (1).pdf');
    expect(safeFileName(''), 'file');
    expect(safeFileName('   '), 'file');
    final long = safeFileName('${'x' * 300}.docx');
    expect(long.length, 120);
    expect(long, endsWith('.docx'));
  });
}
