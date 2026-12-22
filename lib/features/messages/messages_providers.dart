import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/cached_notifier.dart';
import '../auth/session.dart';
import 'message_compose.dart';
import 'messages_models.dart';

/// docs/API.md → Messages & files.
class MessagesApi {
  const MessagesApi(this._t);

  final ApiTransport _t;

  Future<List<Message>> list() async => Message.listFromJson(
    await _t.post('api/message/getMyMessages', {'filterByLabelName': ''}),
  );

  /// Like opening it on the website: the sender can see it was read.
  Future<void> markAsRead(int messageId) =>
      _t.post('api/message/markAsRead', {'messageId': messageId});

  /// 1 archives, 2 brings it back (docs/API.md → Messages).
  Future<void> setArchived(int messageId, bool archived) => _t.post(
    'api/message/archiveMessage',
    {'messageId': messageId, 'archiveType': archived ? 1 : 2},
  );

  /// Answers a message that asks for one (`showReply`).
  Future<void> reply(int messageId, String text) async {
    final res = await _t.post('api/message/reply', {
      'messageId': messageId,
      'response': {'response': text},
    });
    if (res is Map) {
      final error = res['error'];
      if ((error != null && error != false && error != 0 && error != '') ||
          res['success'] == false) {
        throw ApiException('Reply refused: $error', path: 'api/message/reply');
      }
    }
  }

  /// GET with query parameters, as the old client did.
  Future<Uint8List> download(Attachment a) => _t.download(
    'api/message/messageSubmissionDownloadEntry',
    {'messageId': a.messageId, 'submissionId': a.id},
  );
}

final messagesProvider =
    AsyncNotifierProvider<MessagesController, List<Message>>(
      MessagesController.new,
    );

class MessagesController extends CachedNotifier<List<Message>> {
  @override
  Future<List<Message>> load(Session session, ApiTransport t) =>
      MessagesApi(t).list();

  /// Marks [message] as read here and on the server (like the website does
  /// when a message is opened). Offline it stays read here only.
  Future<void> markRead(Message message) async {
    if (!message.unread) return;
    final session = ref.read(sessionProvider);
    if (session == null) return;
    final now = DateTime.now();
    final list = state.value;
    if (list != null) {
      state = AsyncData([
        for (final m in list) m.id == message.id ? m.markedRead(now) : m,
      ]);
    }
    try {
      await MessagesApi(session.transport).markAsRead(message.id);
    } on Object catch (e) {
      debugPrint('dreg: marking a message read failed: ${e.runtimeType}');
    }
  }

  /// Archives [message] (or brings it back); shown at once, undone if the
  /// server refuses.
  Future<void> setArchived(Message message, bool archived) async {
    final session = ref.read(sessionProvider);
    if (session == null) return;
    void put(bool v) {
      final list = state.value;
      if (list == null) return;
      state = AsyncData([
        for (final m in list) m.id == message.id ? m.withArchived(v) : m,
      ]);
    }

    put(archived);
    try {
      await MessagesApi(session.transport).setArchived(message.id, archived);
    } on Object {
      put(message.archived);
      rethrow;
    }
  }

  /// Deletes a received message or withdraws a sent one.
  Future<void> delete(Message message) async {
    final session = ref.read(sessionProvider);
    if (session == null) return;
    await ComposeApi(session.transport).delete(message.id);
    final list = state.value;
    if (list != null) {
      state = AsyncData([
        for (final m in list)
          if (m.id != message.id) m,
      ]);
    }
  }

  /// Sends the answer, then reloads so the conversation shows it.
  Future<void> reply(Message message, String text) async {
    final session = ref.read(sessionProvider);
    if (session == null) return;
    await MessagesApi(session.transport).reply(message.id, text);
    try {
      await refresh();
    } on Object {
      // Sent; the list catches up on the next refresh.
    }
  }
}

/// A sent message's replies and recipients (`getMessage`), loaded when it
/// is opened.
final sentMessageDetailProvider = FutureProvider.autoDispose
    .family<MessageDetail?, int>((ref, id) async {
      final session = ref.watch(sessionProvider);
      if (session == null) return null;
      return ComposeApi(session.transport).message(id);
    });
