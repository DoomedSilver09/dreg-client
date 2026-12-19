import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/account_key.dart';
import '../../core/api/date_shift.dart';
import '../../core/platform.dart';
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_models.dart';
import '../dashboard/dashboard_models.dart';
import 'widget_content.dart';

/// The Android home-screen widgets ("Today" and "Upcoming"). Elsewhere a
/// no-op, so callers never need a platform check.
abstract interface class HomeWidgetSink {
  /// Whether at least one of the widgets is on the home screen.
  Future<bool> placed();

  Future<void> show({
    required WidgetContent today,
    required WidgetContent upcoming,
  });

  /// Routes the user opened from a widget (the launch first, then taps).
  Stream<String> launches();
}

class NoHomeWidgets implements HomeWidgetSink {
  const NoHomeWidgets();
  @override
  Future<bool> placed() async => false;
  @override
  Future<void> show({
    required WidgetContent today,
    required WidgetContent upcoming,
  }) async {}
  @override
  Stream<String> launches() => const Stream.empty();
}

class AndroidHomeWidgets implements HomeWidgetSink {
  const AndroidHomeWidgets();

  static const _today = 'it.dreg.dreg_client.TodayWidgetProvider';
  static const _upcoming = 'it.dreg.dreg_client.UpcomingWidgetProvider';

  /// The pages a widget may open (`dregclient://open/<page>`).
  static const _routes = {'calendar': '/calendar', 'dashboard': '/dashboard'};

  @override
  Future<bool> placed() async {
    try {
      return (await HomeWidget.getInstalledWidgets()).isNotEmpty;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> show({
    required WidgetContent today,
    required WidgetContent upcoming,
  }) async {
    await HomeWidget.saveWidgetData('today', jsonEncode(today.toJson()));
    await HomeWidget.saveWidgetData('upcoming', jsonEncode(upcoming.toJson()));
    await HomeWidget.updateWidget(qualifiedAndroidName: _today);
    await HomeWidget.updateWidget(qualifiedAndroidName: _upcoming);
  }

  @override
  Stream<String> launches() => HomeWidget.launches<String>(
    (uri) => uri.scheme == 'dregclient' && uri.host == 'open'
        ? _routes[uri.pathSegments.firstOrNull]
        : null,
  ).handleError((Object _) {});
}

HomeWidgetSink platformHomeWidgets() =>
    AppPlatform.isAndroid ? const AndroidHomeWidgets() : const NoHomeWidgets();

final homeWidgetsProvider = Provider<HomeWidgetSink>(
  (_) => platformHomeWidgets(),
);

/// The timetable is asked for at most this often for the widget.
const widgetTimetableEvery = Duration(hours: 6);

String _timetableKey(String accountId) =>
    'widgets.timetable.${accountKey(accountId)}';

/// Fills both widgets: "Upcoming" from [upcoming] (the sync just loaded
/// it), "Today" from the timetable, which is loaded with [week] only when
/// the saved one is older than [widgetTimetableEvery] or has no lessons
/// left (Friday afternoon: then next week too). Does nothing, and asks the
/// server nothing, when no widget is placed. Returns whether one is.
Future<bool> refreshHomeWidgets({
  required HomeWidgetSink sink,
  required SharedPreferences prefs,
  required String accountId,
  required List<DashboardDay> upcoming,
  required Future<CalendarWeek> Function(DateTime monday) week,
  required AppLocalizations l10n,
  required DateTime now,
  bool Function()? stillCurrent,

  /// Several accounts saved: the widgets say whose data they show.
  String? accountLabel,
}) async {
  if (!await sink.placed()) return false;
  // The background task has no localization delegates that would load the
  // date names; without this DateFormat throws there.
  await initializeDateFormatting(l10n.localeName);
  final key = _timetableKey(accountId);
  var saved = _SavedTimetable.read(prefs.getString(key));
  final monday = currentSchoolWeek(now);
  final next = monday.add(const Duration(days: 7));

  final stale =
      saved == null ||
      now.difference(saved.fetchedAt) >= widgetTimetableEvery ||
      !saved.weeks.contains(isoDate(monday)) ||
      (dayToShow(saved.days, now) == null &&
          !saved.weeks.contains(isoDate(next)));
  if (stale) {
    try {
      final days = timetableDays(await week(monday));
      final weeks = [isoDate(monday)];
      if (dayToShow(days, now) == null) {
        days.addAll(timetableDays(await week(next)));
        weeks.add(isoDate(next));
      }
      saved = _SavedTimetable(fetchedAt: now, weeks: weeks, days: days);
      await prefs.setString(key, saved.write());
    } on Object catch (e) {
      // Keep showing the saved timetable.
      debugPrint('dreg: widget timetable failed: ${e.runtimeType}');
    }
  }

  // Signed out meanwhile: the widgets were cleared, keep them so.
  if (stillCurrent != null && !stillCurrent()) return true;
  await sink.show(
    today: todayContent(
      l10n: l10n,
      days: saved?.days ?? const [],
      now: now,
      updated: saved?.fetchedAt,
      account: accountLabel,
    ),
    upcoming: upcomingContent(
      l10n: l10n,
      days: upcoming,
      now: now,
      updated: now,
      account: accountLabel,
    ),
  );
  return true;
}

/// After signing out (or switching to the demo): the widgets ask to sign
/// in, and the saved timetable of [accountId] is deleted.
Future<void> clearHomeWidgets({
  required HomeWidgetSink sink,
  required SharedPreferences prefs,
  String? accountId,
  required AppLocalizations l10n,
}) async {
  if (accountId != null) await prefs.remove(_timetableKey(accountId));
  if (!await sink.placed()) return;
  final content = signedOutContent(l10n);
  await sink.show(today: content, upcoming: content);
}

class _SavedTimetable {
  const _SavedTimetable({
    required this.fetchedAt,
    required this.weeks,
    required this.days,
  });

  final DateTime fetchedAt;

  /// Mondays (`yyyy-MM-dd`) of the weeks in [days].
  final List<String> weeks;
  final List<TimetableDay> days;

  String write() => jsonEncode({
    'fetchedAt': fetchedAt.millisecondsSinceEpoch,
    'weeks': weeks,
    'days': [for (final d in days) d.toJson()],
  });

  static _SavedTimetable? read(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, Object?>) return null;
      final at = j['fetchedAt'];
      if (at is! int) return null;
      return _SavedTimetable(
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(at),
        weeks: [
          for (final w in j['weeks'] as List? ?? const [])
            if (w is String) w,
        ],
        days: [
          for (final d in j['days'] as List? ?? const [])
            ?TimetableDay.fromJson(d),
        ],
      );
    } on Object {
      return null;
    }
  }
}
