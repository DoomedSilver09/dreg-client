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
    this.noticed,
  });

  final NewsItem item;
  final DateTime time;
  final FeedTime timeKind;

  /// When the app noticed it, if that is not [time] already (grades: the
  /// teacher's time is [time]; this is when the app first saw the grade).
  final DateTime? noticed;
}

/// Entries of about the last year, newest first: grades with the time they
/// were entered, the website's notifications, and tests/homework with the
/// time the app first saw them. What the server no longer lists (past
/// homework, read notifications) comes from the saved history.
final newsFeedProvider = FutureProvider<List<FeedEntry>>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null) throw StateError('Not signed in');
  final semester = session.config.currentSemester ?? 1;
  final firstSeen = ref.watch(firstSeenProvider);
  final history = ref.watch(newsHistoryProvider);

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
  return mergeFeed(items, history, firstSeen, now: DateTime.now());
});

/// Current [items] plus [history] entries the server no longer lists.
List<FeedEntry> mergeFeed(
  List<NewsItem> items,
  List<({NewsItem item, DateTime noticed})> history,
  Map<String, DateTime?> firstSeen, {
  required DateTime now,
}) {
  final since = now.subtract(const Duration(days: 365));
  final current = {for (final i in items) i.key};
  final entries = [
    for (final i in items) ?_entry(i, firstSeen),
    for (final h in history)
      if (!current.contains(h.item.key))
        ?_entry(h.item, {h.item.key: h.noticed}),
  ];
  final seenKeys = <String>{};
  return [
    for (final e in entries)
      if (e.time.isAfter(since) && seenKeys.add(e.item.key)) e,
  ]..sort((a, b) => b.time.compareTo(a.time));
}

FeedEntry? _entry(NewsItem i, Map<String, DateTime?> firstSeen) {
  if (i.enteredAt case final t?) {
    return FeedEntry(
      item: i,
      time: t,
      timeKind: i.source == 'n' ? FeedTime.sent : FeedTime.entered,
      noticed: firstSeen[i.key],
    );
  }
  if (firstSeen[i.key] case final t?) {
    return FeedEntry(item: i, time: t, timeKind: FeedTime.firstSeen);
  }
  return null;
}
