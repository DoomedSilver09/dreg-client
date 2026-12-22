import '../dashboard/dashboard_models.dart';
import '../grades/grade_math.dart';
import '../grades/grade_models.dart';
import '../notifications/server_notifications.dart';
import 'sync_settings.dart';

enum NewsKind {
  grade,
  observation,
  test,
  homework,
  message,
  absence,

  /// The app's own reminder: a test tomorrow (not something new).
  reminder,

  /// The app's own reminder to sign up for the school canteen.
  mensa,
  other,
}

/// Something a teacher or the school entered, as found during a sync.
class NewsItem {
  const NewsItem({
    required this.key,
    required this.kind,
    required this.text,
    required this.route,
    this.subject,
    this.detail,
    this.enteredAt,
    this.due,
  });

  /// Stable identity, e.g. `d:gradeGroup:1001`. The part before the first
  /// colon is the source (`g` grades, `d` dashboard, `n` notifications).
  final String key;
  final NewsKind kind;

  /// Short text: "Schularbeit: 7½", "Hausaufgabe", the notification title.
  final String text;

  /// Longer text (dashboard subtitle, notification subtitle).
  final String? detail;
  final String? subject;

  /// Exact time it was entered, when the server tells us (grades:
  /// `createdTimeStamp`, notifications: `timeSent`).
  final DateTime? enteredAt;

  /// For tests and homework: the day it is due.
  final DateTime? due;

  /// Where tapping the notification leads.
  final String route;

  String get source => key.substring(0, key.indexOf(':'));

  bool wantedBy(SyncSettings s) => switch (kind) {
    NewsKind.grade || NewsKind.observation => s.grades,
    NewsKind.test || NewsKind.homework => s.homework,
    NewsKind.message => s.messages,
    NewsKind.absence => s.absences,
    NewsKind.reminder || NewsKind.mensa || NewsKind.other => true,
  };
}

/// Turns synced data into [NewsItem]s. Own reminders are not news; grades
/// shown on the dashboard are covered by the grades themselves.
List<NewsItem> newsFrom({
  GradesOverview? grades,
  List<DashboardDay>? upcoming,
  List<ServerNotification>? notifications,
}) => [
  for (final s in grades?.subjects ?? const <SubjectGrades>[])
    for (final g in s.grades)
      if (!g.cancelled)
        NewsItem(
          key:
              'g:${s.id}:${g.id ?? ''}:'
              '${g.createdAt?.millisecondsSinceEpoch ?? ''}:'
              '${g.date?.millisecondsSinceEpoch ?? ''}:${g.raw}:${g.weight}',
          kind: NewsKind.grade,
          subject: s.name,
          text: [
            ?(g.type ?? g.name),
            g.value == null ? g.raw : formatGrade(g.value!),
          ].join(': '),
          enteredAt: g.createdAt,
          route: '/grades',
        ),
  for (final day in upcoming ?? const <DashboardDay>[])
    for (final i in day.items)
      if (_dashboardKind(i) case final kind?)
        NewsItem(
          key: 'd:${i.type.name}:${i.id}',
          kind: kind,
          subject: i.subject,
          text: i.title,
          detail: i.subtitle,
          due: day.date,
          route: '/dashboard',
        ),
  for (final n in notifications ?? const <ServerNotification>[])
    if (_notificationKind(n.type) case final kind?)
      NewsItem(
        key: 'n:${n.id}',
        kind: kind,
        text: n.title,
        detail: n.subtitle,
        enteredAt: n.timeSent,
        route: switch (kind) {
          NewsKind.message => '/messages',
          NewsKind.absence => '/absences',
          _ => '/notifications',
        },
      ),
];

NewsKind? _dashboardKind(DashboardItem i) => switch (i.type) {
  DashboardItemType.gradeGroup => i.isTest ? NewsKind.test : NewsKind.homework,
  DashboardItemType.lessonHomework => NewsKind.homework,
  DashboardItemType.observation => NewsKind.observation,
  _ => null,
};

/// Grades and homework come from their own data (more precise); the bell's
/// copies of them are skipped.
NewsKind? _notificationKind(String? type) {
  final t = (type ?? '').toLowerCase();
  if (t == 'message' || t.contains('message')) return NewsKind.message;
  if (t.contains('absen')) return NewsKind.absence;
  const covered = {
    'grade',
    'gradegroup',
    'homework',
    'lessonhomework',
    'observation',
  };
  return covered.contains(t) ? null : NewsKind.other;
}
