import '../../core/format.dart';
import '../dashboard/dashboard_models.dart';
import '../grades/grade_models.dart';
import '../notifications/server_notifications.dart';
import 'seen_store.dart';
import 'whats_new.dart';

/// Where a sync gets its data. The app passes provider refreshes (so the
/// screens update too); the background task passes plain API calls.
class SyncSources {
  const SyncSources({
    required this.notifications,
    required this.upcoming,
    this.grades,
  });

  final Future<List<ServerNotification>> Function() notifications;
  final Future<List<DashboardDay>> Function() upcoming;

  /// Null: grades are not needed (no notifications wanted).
  final Future<GradesOverview> Function()? grades;
}

class SyncOutcome {
  const SyncOutcome({
    required this.fresh,
    required this.checkedGrades,
    this.reminders = const [],
    this.error,
  });

  /// Tests tomorrow, each reminded once (not counted as news).
  final List<NewsItem> reminders;

  /// New since the last sync.
  final List<NewsItem> fresh;
  final bool checkedGrades;

  /// Set when nothing at all could be loaded (for backoff).
  final Object? error;

  bool get failed => error != null;
}

/// One sync: 2 requests (bell + upcoming dashboard), plus the grades
/// (semester switch + all subjects) when [gradesDue] or the bell has
/// something new. Never throws.
Future<SyncOutcome> runSync({
  required SyncSources sources,
  required SeenStore seen,
  required bool gradesDue,
  required DateTime now,
  int? remindTestsAt,
  ({Set<int> days, int hour})? mensa,
}) async {
  Object? error;
  var loaded = 0;

  Future<T?> attempt<T>(Future<T> Function() load) async {
    try {
      final v = await load();
      loaded++;
      return v;
    } on Object catch (e) {
      error = e;
      return null;
    }
  }

  final notifications = await attempt(sources.notifications);
  final upcoming = await attempt(sources.upcoming);
  final bellHasNews =
      notifications?.any((n) => !seen.contains('n:${n.id}')) ?? false;
  final loadGrades = sources.grades;
  final grades = loadGrades != null && (gradesDue || bellHasNews)
      ? await attempt(loadGrades)
      : null;

  final fresh = await seen.update(
    newsFrom(grades: grades, upcoming: upcoming, notifications: notifications),
    checked: {
      if (grades != null) 'g',
      if (upcoming != null) 'd',
      if (notifications != null) 'n',
    },
    now: now,
  );
  final reminders = <NewsItem>[];
  if (remindTestsAt != null && upcoming != null && now.hour >= remindTestsAt) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    for (final day in upcoming) {
      if (!isSameDay(day.date, tomorrow)) continue;
      for (final i in day.items) {
        if (!i.isTest || i.checked) continue;
        final key =
            'r:${i.type.name}:${i.id}:${tomorrow.year}-${tomorrow.month}-${tomorrow.day}';
        if (await seen.markOnce(key)) {
          reminders.add(
            NewsItem(
              key: key,
              kind: NewsKind.reminder,
              text: i.title,
              subject: i.subject,
              detail: i.subtitle,
              due: day.date,
              route: '/dashboard',
            ),
          );
        }
      }
    }
  }
  if (mensa != null &&
      mensa.days.contains(now.weekday) &&
      now.hour >= mensa.hour &&
      await seen.markOnce('m:${now.year}-${now.month}-${now.day}')) {
    reminders.add(
      NewsItem(
        key: 'm:${now.year}-${now.month}-${now.day}',
        kind: NewsKind.mensa,
        text: '',
        route: '/dashboard',
      ),
    );
  }
  return SyncOutcome(
    fresh: fresh,
    reminders: reminders,
    checkedGrades: grades != null,
    error: loaded == 0 ? error : null,
  );
}
