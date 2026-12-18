import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../dashboard/dashboard_models.dart';
import '../dashboard/dashboard_providers.dart';
import '../grades/grade_models.dart';
import '../grades/grades_providers.dart';
import '../sync/sync_controller.dart';
import '../sync/whats_new.dart';
import 'notifications_providers.dart';
import 'server_notifications.dart';

/// How we know the time of a feed entry.
enum FeedTime {
  /// The server says when the teacher entered it (grades).
  entered,

  /// When the server sent the notification.
  sent,

  /// The server gives no time; this is when the app first saw it.
  firstSeen,
}

class FeedEntry {
  const FeedEntry({
    required this.item,
    required this.time,
    required this.timeKind,
  });

  final NewsItem item;
  final DateTime time;
  final FeedTime timeKind;
}

/// Recent entries (last 60 days), newest first: grades with the time they
/// were entered, the website's notifications, and tests/homework with the
/// time the app first saw them.
final newsFeedProvider = FutureProvider<List<FeedEntry>>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  final semester = session.config.currentSemester ?? 1;
  final firstSeen = ref.watch(firstSeenProvider);

  Object? error;
  Future<T?> guard<T>(Future<T> f) async {
    try {
      return await f;
    } on Object catch (e) {
      error ??= e;
      return null;
    }
  }

  final results = await Future.wait<Object?>([
    guard(ref.watch(serverNotificationsProvider.future)),
    guard(ref.watch(gradesOverviewProvider(semester).future)),
    guard(ref.watch(dashboardProvider(true).future)),
  ]);
  if (results.every((r) => r == null)) throw error!;

  final items = newsFrom(
    notifications: results[0] as List<ServerNotification>?,
    grades: results[1] as GradesOverview?,
    upcoming: results[2] as List<DashboardDay>?,
  );
  final since = DateTime.now().subtract(const Duration(days: 60));
  return [
    for (final i in items)
      if (_entry(i, firstSeen) case final e? when e.time.isAfter(since)) e,
  ]..sort((a, b) => b.time.compareTo(a.time));
});

FeedEntry? _entry(NewsItem i, Map<String, DateTime?> firstSeen) {
  if (i.enteredAt case final t?) {
    return FeedEntry(
      item: i,
      time: t,
      timeKind: i.source == 'n' ? FeedTime.sent : FeedTime.entered,
    );
  }
  if (firstSeen[i.key] case final t?) {
    return FeedEntry(item: i, time: t, timeKind: FeedTime.firstSeen);
  }
  return null;
}
