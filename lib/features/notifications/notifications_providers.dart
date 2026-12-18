import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import 'server_notifications.dart';

final serverNotificationsProvider = FutureProvider<List<ServerNotification>>((
  ref,
) {
  final session = ref.watch(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  return NotificationsApi(session.transport).unread();
});
