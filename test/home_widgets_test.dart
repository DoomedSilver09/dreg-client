import 'package:dreg_client/features/calendar/calendar_api.dart';
import 'package:dreg_client/features/dashboard/dashboard_api.dart';
import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:dreg_client/features/home_widgets/home_widgets.dart';
import 'package:dreg_client/features/home_widgets/widget_content.dart';
import 'package:dreg_client/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart' show Locale;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes/fake_home_widgets.dart';
import 'fakes/fake_school.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('de'));
  final tuesday = DateTime(2026, 12, 15, 10);
  setUpAll(() => initializeDateFormatting('de'));

  group('content', () {
    test('timetable rows: hours, start time, room, tests marked', () async {
      final school = FakeSchool(clock: () => tuesday);
      final week = await CalendarApi(school).week(DateTime.utc(2026, 12, 14));
      final days = timetableDays(week);
      expect(days.map((d) => d.date), [
        '2026-12-14',
        '2026-12-15',
        '2026-12-16',
        '2026-12-17',
        '2026-12-18',
      ]);
      final monday = days.first.rows.first;
      expect(monday.lead, '1.–2.');
      expect(monday.leadSub, '07:50');
      expect(monday.title, 'Mathematik');
      expect(monday.subtitle, 'Raum 2.14');
      final test = days[1].rows.first;
      expect(test.accent, isTrue);
      expect(test.subtitle, startsWith('Raum 2.14 · '));
      expect(days.first.end, isNotNull);
    });

    test('today until the last lesson, then the next school day', () {
      const days = [
        TimetableDay(
          date: '2026-12-15',
          end: 13 * 60,
          rows: [WidgetRow(lead: '1.', title: 'Mathematik')],
        ),
        TimetableDay(
          date: '2026-12-16',
          rows: [WidgetRow(lead: '1.', title: 'Deutsch')],
        ),
      ];
      final morning = todayContent(l10n: l10n, days: days, now: tuesday);
      expect(morning.title, 'Heute · 15. Dez.');
      expect(morning.rows.single.title, 'Mathematik');
      final afternoon = todayContent(
        l10n: l10n,
        days: days,
        now: DateTime(2026, 12, 15, 13, 5),
        updated: DateTime(2026, 12, 15, 7, 30),
      );
      expect(afternoon.title, 'Morgen · 16. Dez.');
      expect(afternoon.footer, 'Stand 07:30');
      final later = todayContent(
        l10n: l10n,
        days: days,
        now: DateTime(2026, 12, 17, 8),
      );
      expect(later.rows, isEmpty);
      expect(later.empty, 'Keine Stunden in den nächsten Tagen');
      expect(later.toJson()['rows'], isEmpty);
    });

    test('upcoming: open items of the next 3 school days', () {
      DashboardItem item(int id, String title, {bool checked = false}) =>
          DashboardItem.fromJson({
            'id': id,
            'type': 'gradeGroup',
            'title': title,
            'label': 'Mathematik',
            'homework': 0,
            'checkable': true,
            'checked': checked,
          })!;
      final days = [
        DashboardDay(date: DateTime(2026, 12, 18), items: [item(1, 'Test')]),
        DashboardDay(
          date: DateTime(2026, 12, 21),
          items: [item(2, 'Erledigt', checked: true), item(3, 'Vektoren')],
        ),
        DashboardDay(date: DateTime(2026, 12, 22), items: [item(4, 'Di')]),
        DashboardDay(date: DateTime(2026, 12, 23), items: [item(5, 'Mi')]),
      ];
      // Friday: Friday, Monday and Tuesday.
      final c = upcomingContent(
        l10n: l10n,
        days: days,
        now: DateTime(2026, 12, 18, 9),
      );
      expect(c.title, 'Anstehend');
      expect(c.rows.map((r) => r.title), ['Test', 'Vektoren', 'Di']);
      expect(c.rows.map((r) => r.lead), ['Heute', 'Montag', 'Dienstag']);
      expect(c.rows.first.accent, isTrue);
      expect(c.rows.first.subtitle, 'Mathematik');
    });

    test('saved timetable days survive a JSON round trip', () {
      const day = TimetableDay(
        date: '2026-12-15',
        end: 780,
        rows: [WidgetRow(lead: '1.', title: 'M', accent: true)],
      );
      final back = TimetableDay.fromJson(day.toJson())!;
      expect(back.end, 780);
      expect(back.rows.single.accent, isTrue);
      expect(back.rows.single.subtitle, isNull);
      expect(TimetableDay.fromJson({'date': 5}), isNull);
    });
  });

  group('refresh', () {
    late SharedPreferences prefs;
    late FakeSchool school;
    late FakeHomeWidgets sink;
    var weeks = <DateTime>[];

    Future<bool> refresh(DateTime now) async => refreshHomeWidgets(
      sink: sink,
      prefs: prefs,
      accountId: 'lena@school',
      upcoming: await DashboardApi(school).days(future: true),
      week: (monday) {
        weeks.add(monday);
        return CalendarApi(school).week(monday);
      },
      l10n: l10n,
      now: now,
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      school = FakeSchool(clock: () => tuesday);
      sink = FakeHomeWidgets();
      weeks = [];
    });

    test('nothing placed: no timetable request, nothing shown', () async {
      sink.isPlaced = false;
      expect(await refresh(tuesday), isFalse);
      expect(weeks, isEmpty);
      expect(sink.shown, isEmpty);
    });

    test('the timetable is asked for at most every 6 hours', () async {
      expect(await refresh(tuesday), isTrue);
      expect(weeks, [DateTime.utc(2026, 12, 14)]);
      expect(sink.shown.last.today.title, startsWith('Heute'));
      expect(sink.shown.last.upcoming.rows, isNotEmpty);

      await refresh(tuesday.add(const Duration(hours: 2)));
      expect(weeks, hasLength(1));
      await refresh(tuesday.add(const Duration(hours: 6)));
      expect(weeks, hasLength(2));
    });

    test('Friday after school: next week too, once', () async {
      final friday = DateTime(2026, 12, 18, 18);
      await refresh(friday);
      expect(weeks, [DateTime.utc(2026, 12, 14), DateTime.utc(2026, 12, 21)]);
      expect(sink.shown.last.today.title, 'Montag · 21. Dez.');
      await refresh(friday.add(const Duration(hours: 1)));
      expect(weeks, hasLength(2));
    });

    test('a failed request keeps the saved timetable', () async {
      await refresh(tuesday);
      school.offline = true;
      await refreshHomeWidgets(
        sink: sink,
        prefs: prefs,
        accountId: 'lena@school',
        upcoming: const [],
        week: CalendarApi(school).week,
        l10n: l10n,
        now: tuesday.add(const Duration(hours: 7)),
      );
      expect(sink.shown.last.today.rows, isNotEmpty);
    });

    test('signing out clears the widgets and the saved timetable', () async {
      await refresh(tuesday);
      await clearHomeWidgets(
        sink: sink,
        prefs: prefs,
        accountId: 'lena@school',
        l10n: l10n,
      );
      expect(sink.shown.last.today.rows, isEmpty);
      expect(
        sink.shown.last.today.empty,
        'Melde dich in der App an, um das Widget zu füllen.',
      );
      expect(prefs.getKeys().where((k) => k.startsWith('widgets.')), isEmpty);
    });
  });
}
