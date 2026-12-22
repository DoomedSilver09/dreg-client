import 'dart:convert';

import '../../core/api/json.dart';

/// A file attached to a message.
class Attachment {
  const Attachment({
    required this.id,
    required this.messageId,
    required this.name,
  });

  final int id;
  final int messageId;

  /// The original file name (from the server; sanitise before using it as
  /// a path, see `safeFileName`).
  final String name;
}

/// One piece of message text with its inline formatting.
class TextRun {
  const TextRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.link,
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final String? link;
}

enum LineKind { text, bullet, ordered, heading }

/// A paragraph of message text.
class TextLine {
  const TextLine(this.runs, {this.kind = LineKind.text});

  final List<TextRun> runs;
  final LineKind kind;

  String get plain => runs.map((r) => r.text).join();
}

/// Message text arrives as a Quill delta inside a JSON string:
/// `{"ops":[{"insert":"Hallo "},{"insert":"Welt","attributes":{"bold":true}},
/// {"insert":"\n"}]}`. Line formats (lists, headings) sit on the "\n".
/// Anything else (plain text, unknown ops, images) degrades to plain text.
List<TextLine> parseMessageText(Object? raw) {
  final text = asString(raw);
  if (text == null || text.isEmpty) return const [];
  List<Object?> ops;
  try {
    final decoded = jsonDecode(text);
    ops = asList(asMap(decoded)?['ops']);
    if (ops.isEmpty) return _plain(text);
  } on FormatException {
    return _plain(text);
  }

  final lines = <TextLine>[];
  var runs = <TextRun>[];
  for (final op in mapsIn(ops)) {
    final insert = op['insert'];
    if (insert is! String) continue; // images, formulas …
    final a = asMap(op['attributes']) ?? const {};
    final parts = insert.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) {
        // A line ends here; its format is on this "\n".
        lines.add(TextLine(runs, kind: _lineKind(a)));
        runs = <TextRun>[];
      }
      if (parts[i].isNotEmpty) {
        final link = asString(a['link']);
        runs.add(
          TextRun(
            parts[i],
            bold: asBool(a['bold']) ?? false,
            italic: asBool(a['italic']) ?? false,
            underline: asBool(a['underline']) ?? false,
            strike: asBool(a['strike']) ?? false,
            link: link != null && _isWebLink(link) ? link : null,
          ),
        );
      }
    }
  }
  if (runs.isNotEmpty) lines.add(TextLine(runs));
  // Drop trailing empty lines.
  while (lines.isNotEmpty && lines.last.plain.trim().isEmpty) {
    lines.removeLast();
  }
  return lines;
}

/// Only http(s) links are made clickable.
bool _isWebLink(String url) {
  final u = Uri.tryParse(url.trim());
  return u != null && (u.scheme == 'https' || u.scheme == 'http');
}

LineKind _lineKind(Map<String, Object?> a) => switch (asString(a['list'])) {
  'bullet' => LineKind.bullet,
  'ordered' => LineKind.ordered,
  _ => a['header'] != null ? LineKind.heading : LineKind.text,
};

List<TextLine> _plain(String text) => [
  for (final l in text.trimRight().split('\n')) TextLine([TextRun(l)]),
];

class Message {
  const Message({
    required this.id,
    required this.subject,
    required this.lines,
    this.sentAt,
    this.readAt,
    this.from,
    this.recipients,
    this.attachments = const [],
    this.outgoing = false,
    this.archived = false,
    this.canArchive = false,
    this.canReply = false,
    this.needsResponse = false,
    this.response,
    this.history = const [],
    this.fromUserId,
    this.labels = const {},
    this.deleteMode = 0,
    this.rawText,
  });

  /// The sender's user id (for "Reply": a new message to them).
  final int? fromUserId;

  /// The website's folders: `label_incoming`, `label_outgoing`,
  /// `label_archived`, `label_all`, `label_shared` (name without prefix).
  final Map<String, bool> labels;

  /// `deleteMessageEnabled`: 0 no, 1 delete, 2 withdraw (sent messages).
  final int deleteMode;

  /// The text as stored (a Quill delta string), to quote it.
  final String? rawText;

  final int id;

  /// Sent by the user (the "Sent" tab).
  final bool outgoing;
  final bool archived;

  /// The server lets this message be archived / brought back.
  final bool canArchive;

  /// The sender asked for an answer (`showReply`).
  final bool canReply;
  final bool needsResponse;

  /// The user's answer or the server's badge for it, if any.
  final String? response;

  /// Earlier answers in this conversation (`historyString`).
  final List<TextLine> history;
  final String subject;
  final List<TextLine> lines;
  final DateTime? sentAt;

  /// null = unread.
  final DateTime? readAt;
  final String? from;
  final String? recipients;
  final List<Attachment> attachments;

  bool get unread => readAt == null;

  String get plainText => lines.map((l) => l.plain).join('\n');

  Message markedRead(DateTime at) => _copy(readAt: readAt ?? at);

  Message withArchived(bool value) => _copy(archived: value);

  Message _copy({DateTime? readAt, bool? archived}) => Message(
    id: id,
    subject: subject,
    lines: lines,
    sentAt: sentAt,
    readAt: readAt ?? this.readAt,
    from: from,
    recipients: recipients,
    attachments: attachments,
    outgoing: outgoing,
    archived: archived ?? this.archived,
    canArchive: canArchive,
    canReply: canReply,
    needsResponse: needsResponse,
    response: response,
    history: history,
    fromUserId: fromUserId,
    labels: {...labels, 'archived': ?archived},
    deleteMode: deleteMode,
    rawText: rawText,
  );

  static Message? fromJson(Map<String, Object?> json) {
    // Sometimes wrapped: {"message": {...}}.
    final j = asMap(json['message']) ?? json;
    final id = asInt(j['id']);
    if (id == null) return null;
    final outgoing =
        asBool(j['label_outgoing']) ?? (asBool(j['label_incoming']) == false);
    final archived =
        (asBool(j['label_archived']) ?? false) ||
        (asBool(j['archived']) ?? false) ||
        (asBool(j['rarchived']) ?? false);
    return Message(
      fromUserId: asInt(j['fromUserId']),
      labels: {
        for (final e in j.entries)
          if (e.key.startsWith('label_')) e.key.substring(6): ?asBool(e.value),
      },
      deleteMode: asInt(j['deleteMessageEnabled']) ?? 0,
      rawText: asString(j['text']),
      outgoing: outgoing,
      archived: archived,
      canArchive: (asInt(j['archiveMessageEnabled']) ?? 0) > 0,
      canReply: asBool(j['showReply']) ?? false,
      needsResponse: asBool(j['needsResponse']) ?? false,
      response: asText(j['response']) ?? asText(j['badge']),
      history: parseMessageText(j['historyString']),
      id: id,
      subject: asText(j['subject']) ?? '',
      lines: parseMessageText(j['text']),
      sentAt: asDateTime(j['timeSent']),
      readAt: asDateTime(j['timeRead']),
      from: asText(j['fromName']),
      recipients: asText(j['recipientString']),
      attachments: [
        for (final s in mapsIn(j['submissions']))
          if (asString(s['type']) == 'file' &&
              (asBool(s['isDownloadable']) ?? true))
            if (asInt(s['id']) case final sid?)
              Attachment(
                id: sid,
                messageId: asInt(s['messageId']) ?? id,
                name: asText(s['originalName']) ?? asText(s['file']) ?? '$sid',
              ),
      ],
    );
  }

  /// Newest first.
  static List<Message> listFromJson(Object? json) =>
      [for (final m in mapsIn(json)) ?Message.fromJson(m)]..sort(
        (a, b) => (b.sentAt ?? DateTime(0)).compareTo(a.sentAt ?? DateTime(0)),
      );
}

/// A server-provided file name made safe for the local file system.
String safeFileName(String name) {
  // Letters, digits and a few harmless characters only: the name ends up
  // in paths and is handed to other apps.
  var s = name
      .trim()
      .replaceAll(RegExp(r'[^\p{L}\p{N} ._()\[\]-]', unicode: true), '_')
      .replaceAll(RegExp(r'^\.+'), '_');
  if (s.isEmpty) s = 'file';
  if (s.length > 120) {
    final dot = s.lastIndexOf('.');
    final ext = dot > 0 && s.length - dot <= 10 ? s.substring(dot) : '';
    s = s.substring(0, 120 - ext.length) + ext;
  }
  return s;
}
