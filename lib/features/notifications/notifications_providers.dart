import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_transport.dart';
import '../../core/cached_notifier.dart';
import '../auth/session.dart';
import 'server_notifications.dart';

/// The website's notification bell (read-only).
final serverNotificationsProvider =
    AsyncNotifierProvider<
      ServerNotificationsController,
      List<ServerNotification>
    >(ServerNotificationsController.new);

class ServerNotificationsController
    extends CachedNotifier<List<ServerNotification>> {
  @override
  Future<List<ServerNotification>> load(Session session, ApiTransport t) =>
      NotificationsApi(t).unread();
}
