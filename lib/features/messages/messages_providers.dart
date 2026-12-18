import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/cached_notifier.dart';
import '../auth/session.dart';
import 'messages_models.dart';

/// docs/API.md → Messages & files.
class MessagesApi {
  const MessagesApi(this._t);

  final ApiTransport _t;

  Future<List<Message>> list() async =>
      Message.listFromJson(await _t.post('api/message/getMyMessages'));

  /// Like opening it on the website: the sender can see it was read.
  Future<void> markAsRead(int messageId) =>
      _t.post('api/message/markAsRead', {'messageId': messageId});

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
}
