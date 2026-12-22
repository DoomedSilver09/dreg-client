import 'dart:convert';
import 'dart:typed_data';

import '../../core/api/api_transport.dart';
import '../../core/api/json.dart';

/// Writing messages, the way the website does it (docs/API.md → Messages →
/// Writing): search recipients, ask the server who that means, pick, send.
/// The server's recipient objects are sent back unchanged, so fields the
/// app does not know survive.

/// A display name for a recipient or one of its people. The website's
/// template is not public; these are the usual field names.
String recipientName(Map<String, Object?> r) {
  for (final k in const [
    'name',
    'label',
    'fullName',
    'displayName',
    'title',
    'text',
  ]) {
    if (asText(r[k]) case final v?) return v;
  }
  final full = [
    asText(r['lastName']),
    asText(r['firstName']),
  ].nonNulls.join(' ');
  return full.isEmpty ? '#${asString(r['id']) ?? '?'}' : full;
}

/// A reply option or visibility choice from `getTypes`.
String optionName(Map<String, Object?> o) {
  for (final k in const ['name', 'label', 'title', 'description', 'text']) {
    if (asText(o[k]) case final v?) return v;
  }
  return '#${asString(o['typeId'] ?? o['id']) ?? '?'}';
}

bool sameRecipient(Map<String, Object?> a, Map<String, Object?> b) =>
    '${a['id']}' == '${b['id']}' && '${a['type']}' == '${b['type']}';

/// Who the chosen groups mean, each person with a check box.
class RecipientDetails {
  RecipientDetails(this.total, this.groups);

  final int total;

  /// The server's groups, copied so `selected` can be changed; each has
  /// `details` (the people).
  final List<Map<String, Object?>> groups;

  static RecipientDetails fromJson(Object? json) {
    final j = asMap(json) ?? const {};
    final groups = [
      for (final g in mapsIn(j['recipientsDetails']))
        {
          ...g,
          'details': [
            for (final d in mapsIn(g['details']))
              // The website re-enables everyone before showing the list.
              {...d, 'disabled': false},
          ],
        },
    ];
    return RecipientDetails(asInt(j['recipientsNumber']) ?? 0, groups);
  }

  Iterable<Map<String, Object?>> get people sync* {
    for (final g in groups) {
      yield* (g['details'] as List).cast<Map<String, Object?>>();
    }
  }

  int get selected => people.where((p) => p['selected'] == true).length;

  void selectAll(bool on) {
    for (final p in people) {
      p['selected'] = on;
    }
  }
}

class MessageTypes {
  const MessageTypes(this.types, this.permissions);

  /// Reply options ("Antwortmöglichkeiten"): `typeId`, `responseRequired`,
  /// `signatureRequired`.
  final List<Map<String, Object?>> types;

  /// Who can see the replies: `id`.
  final List<Map<String, Object?>> permissions;

  static MessageTypes fromJson(Object? json) {
    final j = asMap(json) ?? const {};
    return MessageTypes(
      mapsIn(j['types']).toList(),
      mapsIn(j['permissions']).toList(),
    );
  }
}

/// A message's text as the website stores it: a Quill delta, as a JSON
/// string. [quote] (the original, when answering or forwarding) follows
/// after a heading line, in italics.
String deltaText(
  String text, {
  String? quoteHeading,
  List<Map<String, Object?>> quote = const [],
}) {
  final ops = <Map<String, Object?>>[
    {'insert': text.endsWith('\n') ? text : '$text\n'},
  ];
  if (quote.isNotEmpty) {
    ops.add({'insert': '\n\n'});
    if (quoteHeading != null) {
      ops.add({
        'insert': quoteHeading,
        'attributes': {'italic': true},
      });
      ops.add({'insert': '\n\n'});
    }
    for (final op in quote) {
      final insert = op['insert'];
      if (insert is! String) continue;
      ops.add({
        'insert': insert,
        if (insert.trim().isNotEmpty) 'attributes': {'italic': true},
      });
    }
  }
  return jsonEncode({'ops': ops});
}

/// The ops of a message's stored text (empty for plain or broken text).
List<Map<String, Object?>> deltaOps(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    return mapsIn(asMap(jsonDecode(raw))?['ops']).toList();
  } on FormatException {
    return [
      {'insert': '$raw\n'},
    ];
  }
}

/// The server said no; [code] is its `error` (e.g. a message key).
class SendRefused extends ApiException {
  const SendRefused(this.code) : super('Message refused');

  final String code;
}

class ComposeApi {
  const ComposeApi(this._t);

  final ApiTransport _t;

  /// The website searches from two characters on.
  Future<List<Map<String, Object?>>> search(String filter) async =>
      mapsIn(await _t.post('api/message/getRecipients', {'filter': filter}))
          .toList();

  /// The sender of a message as a recipient (for "Reply").
  Future<List<Map<String, Object?>>> initialRecipients(
    List<int> userIds,
  ) async => mapsIn(
    await _t.post('api/message/getInitialRecipients', {
      'initialRecipientIds': userIds,
    }),
  ).toList();

  Future<RecipientDetails> details(List<Map<String, Object?>> groups) async =>
      RecipientDetails.fromJson(
        await _t.post('api/message/getRecipientsDetails', {
          'recipientGroups': groups,
        }),
      );

  Future<MessageTypes> types() async =>
      MessageTypes.fromJson(await _t.post('api/message/getTypes'));

  /// Sends the message; [submissions] are forwarded attachments.
  Future<void> send({
    required RecipientDetails recipients,
    required String subject,
    required String text,
    required Map<String, Object?> type,
    required Map<String, Object?> permission,
    List<Map<String, Object?>> submissions = const [],
  }) async {
    final res = await _t.post('api/message/sendMessage', {
      'recipientsDetails': recipients.groups,
      'message': {
        'subject': subject,
        'text': text,
        'signatureRequired': asBool(type['signatureRequired']) ?? false,
        'responseRequired': asBool(type['responseRequired']) ?? false,
        'responseType': type['typeId'],
        'permission': permission['id'],
        'submissions': submissions,
      },
    });
    final j = asMap(res);
    if (j != null && j['success'] != true && j['success'] != 1) {
      throw SendRefused(asText(j['error']) ?? 'unknown');
    }
  }

  /// Uploads a new attachment, like the website's file upload; the answer's
  /// `submissionId` goes into the message as a `temporary` submission.
  Future<Map<String, Object?>> upload(Uint8List bytes, String name) async {
    final j = asMap(
      await _t.upload(
        'api/message/messageSubmissionUpload',
        bytes: bytes,
        fileName: name,
        fields: {'title': name},
      ),
    );
    final id = asInt(j?['submissionId']) ?? asInt(j?['entryId']);
    if (j == null || j['error'] != null || id == null || id == 0) {
      throw SendRefused(
        asText(j?['message']) ?? asText(j?['error']) ?? 'upload',
      );
    }
    return {
      'kind': 'temporary',
      'submissionId': id,
      'originalName': asText(j['originalName']) ?? name,
    };
  }

  /// Deletes a received message, or withdraws a sent one.
  Future<void> delete(int messageId) =>
      _t.post('api/message/deleteMessage', {'messageId': messageId});

  /// A sent message with its replies and recipients.
  Future<MessageDetail> message(int messageId) async => MessageDetail.fromJson(
    await _t.post('api/message/getMessage', {'messageId': messageId}),
  );
}

/// Replies to a sent message (field names not confirmed: shown as found).
class MessageDetail {
  const MessageDetail(this.recipients, this.replies);

  final List<String> recipients;
  final List<({String who, String? text, DateTime? at})> replies;

  static MessageDetail fromJson(Object? json) {
    final j = asMap(json) ?? const {};
    final names = j['messageRecipientNames'];
    return MessageDetail(
      [
        ?asText(names),
        for (final n in asList(names))
          ?asText(n) ?? (asMap(n) == null ? null : recipientName(asMap(n)!)),
      ],
      [
        for (final r in mapsIn(j['replies']))
          (
            who:
                asText(r['fromName']) ??
                asText(r['userName']) ??
                asText(r['name']) ??
                recipientName(r),
            text:
                asText(r['response']) ??
                asText(asMap(r['response'])?['response']) ??
                asText(r['text']),
            at: asDateTime(r['timeSent']) ?? asDateTime(r['time']),
          ),
      ],
    );
  }
}
