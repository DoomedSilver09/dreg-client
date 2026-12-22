import 'dart:io';

import 'package:dreg_client/features/certificate/certificate.dart';
import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:dreg_client/features/dashboard/study_plan.dart';
import 'package:dreg_client/features/grades/grade_models.dart';
import 'package:dreg_client/features/grades/grades_export.dart';
import 'package:dreg_client/features/notifications/notifications_page.dart';
import 'package:dreg_client/features/subjects/subject_looks.dart';
import 'package:dreg_client/features/sync/seen_store.dart';
import 'package:dreg_client/features/sync/sync_engine.dart';
import 'package:dreg_client/features/sync/whats_new.dart';
import 'package:dreg_client/l10n/app_localizations_de.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

DashboardItem _test(int id, String subject, {bool checked = false}) =>
    DashboardItem(
      id: id,
      type: DashboardItemType.gradeGroup,
      title: 'Schularbeit',
      subject: subject,
      checked: checked,
    );

void main() {
  setUpAll(() => initializeDateFormatting('de'));
  final l10n = AppLocalizationsDe();
  final now = DateTime(2026, 12, 15, 10);
  DateTime inDays(int d) => DateTime(2026, 12, 15 + d);

  test('subject short names and saved looks', () {
    expect(subjectShort('Mathematik', null), 'MAT');
    expect(subjectShort('Mathematik', const SubjectLook(short: 'M')), 'M');
    expect(subjectShort('3D', null), 'D');
    const look = SubjectLook(color: 0xFF00897B, short: 'Ma', focus: true);
    final back = SubjectLook.fromJson(look.toJson());
    expect((back.color, back.short, back.focus), (0xFF00897B, 'Ma', true));
    expect(SubjectLook.fromJson('nonsense').isEmpty, isTrue);
  });

  test('study plan: 3 and 1 days before, focus subjects more often', () {
    final days = [
      DashboardDay(date: inDays(1), items: [_test(1, 'Englisch')]),
      DashboardDay(date: inDays(2), items: [_test(2, 'Physik')]),
      DashboardDay(date: inDays(3), items: [_test(3, 'Mathematik')]),
      DashboardDay(date: inDays(5), items: [_test(4, 'Deutsch')]),
      DashboardDay(date: inDays(3), items: [_test(5, 'Latein', checked: true)]),
    ];
    final plain = studyPlan(days, const {}, now);
    expect(plain.map((t) => t.subject), ['Englisch', 'Mathematik']);
    final focused = studyPlan(days, {
      'Physik': const SubjectLook(focus: true),
      'Deutsch': const SubjectLook(focus: true),
    }, now);
    expect(focused.map((t) => (t.subject, t.daysLeft)), [
      ('Englisch', 1),
      ('Physik', 2),
      ('Mathematik', 3),
      ('Deutsch', 5),
    ]);
  });

  group('export', () {
    final overview = GradesOverview(
      subjects: [
        SubjectGrades(
          id: 1,
          name: 'Mathematik',
          grades: [
            Grade(
              raw: '7½',
              value: 7.5,
              weight: 100,
              date: DateTime(2026, 11, 2),
              type: 'Schularbeit',
              name: 'Funktionen; Teil "A"',
              createdAt: DateTime(2026, 11, 2, 14, 5),
            ),
          ],
          absences: 0,
        ),
      ],
    );

    test('CSV: header, German decimals, quoting', () {
      final lines = gradesCsv(overview, l10n).trim().split('\r\n');
      expect(lines.first, startsWith('Fach;Datum;Art;Note;Gewichtung'));
      expect(
        lines[1],
        'Mathematik;2026-11-02;Schularbeit;7,5;100;"Funktionen; Teil ""A""";2026-11-02 14:05;',
      );
    });

    test('PDF is a PDF', () async {
      final bytes = await gradesPdf(
        overview,
        l10n,
        semester: 1,
        student: 'Lena Muster',
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  test('report card: table rows, heading and text', () {
    final c = Certificate.parse(
      File('test/fixtures/certificate.html').readAsStringSync(),
    );
    expect(c.headings, ['Zeugnis 1. Semester 2026/27']);
    expect(c.rows.first, ['Fach', 'Note']);
    expect(c.rows[3], ['Mathematik', '6']);
    expect(c.text, contains('Lena Muster, Klasse 3A'));
    expect(Certificate.parse('<div>  </div>').isEmpty, isTrue);
  });

  test('news filters', () {
    expect(newsFilterMatches(NewsFilter.grades, NewsKind.observation), isTrue);
    expect(newsFilterMatches(NewsFilter.school, NewsKind.reminder), isTrue);
    expect(newsFilterMatches(NewsFilter.messages, NewsKind.grade), isFalse);
    expect(newsFilterMatches(NewsFilter.all, NewsKind.absence), isTrue);
  });

  test('test reminder the evening before, once', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final seen = SeenStore(prefs, 'lena@tfobz');
    final days = [
      DashboardDay(
        date: inDays(1),
        items: [_test(1, 'Mathematik'), _test(2, 'Latein', checked: true)],
      ),
      DashboardDay(date: inDays(2), items: [_test(3, 'Englisch')]),
    ];
    Future<SyncOutcome> run(DateTime at, int? hour) => runSync(
      sources: SyncSources(
        notifications: () async => const [],
        upcoming: () async => days,
      ),
      seen: seen,
      gradesDue: false,
      now: at,
      remindTestsAt: hour,
    );
    expect((await run(now, 18)).reminders, isEmpty); // 10:00, too early
    expect((await run(DateTime(2026, 12, 15, 19), null)).reminders, isEmpty);
    final evening = await run(DateTime(2026, 12, 15, 18, 5), 18);
    expect(evening.reminders.map((r) => (r.kind, r.subject)), [
      (NewsKind.reminder, 'Mathematik'),
    ]);
    expect(evening.fresh.where((i) => i.kind == NewsKind.reminder), isEmpty);
    expect((await run(DateTime(2026, 12, 15, 19), 18)).reminders, isEmpty);
  });
}
