import 'dart:convert';
import 'dart:io';

import 'package:dreg_client/features/calendar/tests_list.dart';
import 'package:dreg_client/features/classbook/classbook.dart';
import 'package:dreg_client/features/classbook/materials.dart';
import 'package:dreg_client/features/dashboard/countdowns.dart';
import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:dreg_client/features/export/export_page.dart';
import 'package:dreg_client/features/grades/grade_insights.dart';
import 'package:dreg_client/features/grades/grade_models.dart';
import 'package:dreg_client/features/sync/seen_store.dart';
import 'package:dreg_client/features/sync/sync_engine.dart';
import 'package:dreg_client/features/sync/whats_new.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Object? _fixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync());

Grade _g(double v, DateTime d) =>
    Grade(raw: '$v', value: v, weight: 100, date: d);

DashboardItem _item(int id, String title, {String? subject, int? kind}) =>
    DashboardItem(
      id: id,
      type: DashboardItemType.gradeGroup,
      title: title,
      subject: subject,
      homeworkKind: kind,
    );

void main() {
  test('school year countdowns', () {
    expect(easterSunday(2027), DateTime(2027, 3, 28));
    expect(easterSunday(2026), DateTime(2026, 4, 5));
    final now = DateTime(2026, 12, 22, 11);
    final y = SchoolYear.of(now);
    final next = y.nextBreak(now)!;
    expect((next.kind, next.days), (BreakKind.christmas, 2));
    expect(next.progress, greaterThan(0.9));
    final d = y.nextDeadline(now);
    expect((d.semester, d.days, d.date), (1, 40, DateTime(2027, 1, 31)));
    final spring = DateTime(2027, 3, 1);
    expect(SchoolYear.of(spring).nextBreak(spring)!.kind, BreakKind.easter);
    expect(SchoolYear.of(spring).nextDeadline(spring).semester, 2);
  });

  test('report card average, trend, strongest subject', () {
    final now = DateTime(2026, 12, 15);
    final o = GradesOverview(
      subjects: [
        SubjectGrades(
          id: 1,
          name: 'Mathematik',
          grades: [_g(8, DateTime(2026, 10, 1)), _g(5, DateTime(2026, 12, 10))],
        ),
        SubjectGrades(
          id: 2,
          name: 'Englisch',
          grades: [_g(8.5, DateTime(2026, 10, 2))],
        ),
      ],
    );
    expect(reportCardAverage(o), 8); // 6.5 → 7, 8.5 → 9
    expect(trendOf(o, now), Trend.falling);
    expect(strongestSubject(o)?.name, 'Englisch');
    expect(runningAverage(o.subjects.first).map((p) => p.average), [8, 6.5]);
  });

  test('class register lessons from the server', () {
    final lessons = ClassLesson.listFrom(_fixture('lesson_student.json'));
    expect(lessons.length, 3);
    final math = lessons.firstWhere((l) => l.subject == 'Mathematik');
    expect(
      (math.date, math.hour, math.toHour, math.classId, math.subjectId),
      (DateTime(2026, 12, 16), 1, 2, 42, 3),
    );
    expect(math.teachers, ['Maria Rossi']);
    expect(math.homework, ['Hausaufgabe: S. 58 Nr. 3, 4']);
    expect(lessons.last.teachers, ['Anna Bauer']);
    expect(lessons.last.substitute, isTrue);
    expect(ClassLesson.listFrom({'data': []}), isEmpty);
    expect(ClassLesson.listFrom('<html>'), isEmpty);
  });

  test('materials course', () {
    final c = MaterialCourse.fromJson(
      _fixture('course_content.json'),
      'Mathematik',
    )!;
    expect(c.title, 'Mathematik 3A');
    expect(c.topics.single.entries.map((e) => (e.title, e.url)), [
      ('Arbeitsblatt Einsetzungsverfahren', null),
      ('Erklärvideo', 'https://example.org/video'),
      ('Formelsammlung', null),
    ]);
    expect(
      MaterialEntry.fromJson({'title': 'x', 'url': 'javascript:alert(1)'})?.url,
      isNull,
    );
  });

  test('tests split, calendar file and CSV sections', () {
    final days = [
      DashboardDay(
        date: DateTime(2026, 12, 10),
        items: [_item(1, 'Schularbeit', subject: 'Mathematik')],
      ),
      DashboardDay(
        date: DateTime(2026, 12, 18),
        items: [
          _item(2, 'Test', subject: 'Englisch'),
          _item(3, 'Hausaufgabe', kind: 1),
        ],
      ),
    ];
    final s = splitTests(days, DateTime(2026, 12, 15));
    expect((s.upcoming.single.item.id, s.past.single.item.id), (2, 1));
    final ics = testsIcs([
      (
        date: DateTime(2026, 12, 18),
        item: _item(2, 'Test; Teil 1', subject: 'Englisch'),
      ),
    ], DateTime.utc(2026, 12, 15, 10));
    expect(ics, contains('DTSTART;VALUE=DATE:20261218'));
    expect(ics, contains(r'SUMMARY:Englisch: Test\; Teil 1'));
    expect(ics.split('\r\n').first, 'BEGIN:VCALENDAR');
    final csv = sectionsCsv([
      const ExportSection(
        'Noten',
        ['Fach', 'Note'],
        [
          ['Mathe', '7'],
        ],
      ),
    ]);
    expect(csv, 'Noten\r\nFach;Note\r\nMathe;7');
  });

  test('canteen reminder on chosen days, once', () async {
    SharedPreferences.setMockInitialValues({});
    final seen = SeenStore(await SharedPreferences.getInstance(), 'lena@tfobz');
    Future<SyncOutcome> run(DateTime at) => runSync(
      sources: SyncSources(
        notifications: () async => const [],
        upcoming: () async => const [],
      ),
      seen: seen,
      gradesDue: false,
      now: at,
      mensa: (days: {2}, hour: 9),
    );
    expect(
      (await run(DateTime(2026, 12, 15, 8))).reminders,
      isEmpty,
    ); // Tuesday, too early
    expect(
      (await run(DateTime(2026, 12, 15, 9, 10))).reminders.single.kind,
      NewsKind.mensa,
    );
    expect((await run(DateTime(2026, 12, 15, 11))).reminders, isEmpty);
    expect(
      (await run(DateTime(2026, 12, 16, 10))).reminders,
      isEmpty,
    ); // Wednesday
  });
}
