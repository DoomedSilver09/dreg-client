import 'package:intl/intl.dart';

import '../../core/api/date_shift.dart';
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_models.dart';
import '../dashboard/dashboard_models.dart';

/// One line of a home-screen widget, already formatted.
class WidgetRow {
  const WidgetRow({
    required this.lead,
    this.leadSub,
    required this.title,
    this.subtitle,
    this.accent = false,
  });

  /// Left column, e.g. "1.–2." or "Morgen".
  final String lead;

  /// Under [lead], e.g. "07:50".
  final String? leadSub;
  final String title;
  final String? subtitle;

  /// Tests: drawn in the warning colour.
  final bool accent;

  Map<String, Object?> toJson() => {
    'lead': lead,
    'leadSub': ?leadSub,
    'title': title,
    'subtitle': ?subtitle,
    if (accent) 'accent': true,
  };

  static WidgetRow fromJson(Map<String, Object?> j) => WidgetRow(
    lead: '${j['lead'] ?? ''}',
    leadSub: j['leadSub'] as String?,
    title: '${j['title'] ?? ''}',
    subtitle: j['subtitle'] as String?,
    accent: j['accent'] == true,
  );
}

/// What one widget shows. The Android side only draws these strings, so
/// all formatting and language choices happen here.
class WidgetContent {
  const WidgetContent({
    required this.title,
    this.rows = const [],
    required this.empty,
    this.footer,
  });

  final String title;
  final List<WidgetRow> rows;

  /// Shown when [rows] is empty.
  final String empty;

  /// e.g. "Stand 14:05".
  final String? footer;

  Map<String, Object?> toJson() => {
    'title': title,
    'rows': [for (final r in rows) r.toJson()],
    'empty': empty,
    'footer': ?footer,
  };
}

/// The lessons of one school day, formatted for the "Today" widget.
class TimetableDay {
  const TimetableDay({required this.date, this.end, required this.rows});

  /// `yyyy-MM-dd`.
  final String date;

  /// Minutes after midnight when the last lesson ends, if known.
  final int? end;
  final List<WidgetRow> rows;

  Map<String, Object?> toJson() => {
    'date': date,
    'end': ?end,
    'rows': [for (final r in rows) r.toJson()],
  };

  static TimetableDay? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final date = json['date'];
    final rows = json['rows'];
    if (date is! String || rows is! List) return null;
    return TimetableDay(
      date: date,
      end: json['end'] is int ? json['end'] as int : null,
      rows: [
        for (final r in rows)
          if (r is Map<String, Object?>) WidgetRow.fromJson(r),
      ],
    );
  }
}

String _hours(Lesson l) =>
    l.fromHour == l.toHour ? '${l.fromHour}.' : '${l.fromHour}.–${l.toHour}.';

String _time(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// The days of a timetable week that have lessons, ready for the widget.
List<TimetableDay> timetableDays(CalendarWeek week) => [
  for (final day in week.days)
    if (day.lessons.isNotEmpty)
      TimetableDay(
        date: isoDate(day.date),
        end: day.lessons
            .map((l) => l.end)
            .whereType<int>()
            .fold<int?>(null, (a, b) => a == null || b > a ? b : a),
        rows: [
          for (final l in [
            ...day.lessons,
          ]..sort((a, b) => a.fromHour.compareTo(b.fromHour)))
            WidgetRow(
              lead: _hours(l),
              leadSub: l.start == null ? null : _time(l.start!),
              title: l.subject,
              subtitle: [
                ...l.rooms,
                for (final e in l.exams)
                  if (e.isTest) e.name,
              ].join(' · ').nullIfEmpty,
              accent: l.hasTest,
            ),
        ],
      ),
];

/// The day the "Today" widget shows: today until its last lesson ends,
/// otherwise the next day with lessons. Null if [days] has none left.
TimetableDay? dayToShow(Iterable<TimetableDay> days, DateTime now) {
  final today = isoDate(now);
  final minutes = now.hour * 60 + now.minute;
  final sorted = [...days]..sort((a, b) => a.date.compareTo(b.date));
  for (final d in sorted) {
    final c = d.date.compareTo(today);
    if (c < 0) continue;
    if (c == 0 && d.end != null && minutes >= d.end!) continue;
    return d;
  }
  return null;
}

String _dayLabel(AppLocalizations l10n, String iso, DateTime now) {
  final date = DateTime.parse(iso);
  final today = DateTime(now.year, now.month, now.day);
  final days = DateTime(
    date.year,
    date.month,
    date.day,
  ).difference(today).inDays;
  return switch (days) {
    0 => l10n.today,
    1 => l10n.tomorrow,
    _ => DateFormat.EEEE(l10n.localeName).format(date),
  };
}

/// "Stand 10:15", with several accounts "Lena · Stand 10:15".
String? _footer(AppLocalizations l10n, DateTime? updated, String? account) {
  final time = updated == null
      ? null
      : l10n.widgetUpdated(DateFormat.Hm(l10n.localeName).format(updated));
  if (account == null) return time;
  return time == null ? account : l10n.widgetFooterAccount(account, time);
}

/// "Today": the lessons of [dayToShow].
WidgetContent todayContent({
  required AppLocalizations l10n,
  required Iterable<TimetableDay> days,
  required DateTime now,
  DateTime? updated,

  /// Several accounts saved: whose data this is.
  String? account,
}) {
  final day = dayToShow(days, now);
  if (day == null) {
    return WidgetContent(
      title: l10n.widgetTimetable,
      empty: l10n.widgetNoLessons,
      footer: _footer(l10n, updated, account),
    );
  }
  final date = DateTime.parse(day.date);
  final label = _dayLabel(l10n, day.date, now);
  return WidgetContent(
    title: '$label · ${DateFormat.MMMd(l10n.localeName).format(date)}',
    rows: day.rows,
    empty: l10n.widgetNoLessons,
    footer: _footer(l10n, updated, account),
  );
}

/// How many school days (Monday to Friday) "Upcoming" looks ahead.
const upcomingSchoolDays = 3;

/// "Upcoming": open homework, tests and reminders of the next three school
/// days, starting today.
WidgetContent upcomingContent({
  required AppLocalizations l10n,
  required List<DashboardDay> days,
  required DateTime now,
  DateTime? updated,

  /// Several accounts saved: whose data this is.
  String? account,
}) {
  final wanted = <String>{};
  for (
    var d = DateTime.utc(now.year, now.month, now.day);
    wanted.length < upcomingSchoolDays;
    d = d.add(const Duration(days: 1))
  ) {
    if (d.weekday <= DateTime.friday) wanted.add(isoDate(d));
  }
  final rows = <WidgetRow>[];
  for (final day in [...days]..sort((a, b) => a.date.compareTo(b.date))) {
    final iso = isoDate(day.date);
    if (!wanted.contains(iso)) continue;
    for (final item in day.items) {
      if (item.checked) continue;
      rows.add(
        WidgetRow(
          lead: _dayLabel(l10n, iso, now),
          title: item.title,
          subtitle: item.subject,
          accent: item.isTest,
        ),
      );
    }
  }
  return WidgetContent(
    title: l10n.dashboardUpcoming,
    rows: rows,
    empty: l10n.widgetNothingUpcoming,
    footer: _footer(l10n, updated, account),
  );
}

/// Both widgets after signing out (or in the demo).
WidgetContent signedOutContent(AppLocalizations l10n) =>
    WidgetContent(title: l10n.appTitle, empty: l10n.widgetSignIn);

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
