import 'dart:convert';

import 'package:dreg_client/features/grades/grade_math.dart';
import 'package:dreg_client/features/grades/grade_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

Grade g(String raw, {int weight = 100, bool cancelled = false}) => Grade(
  raw: raw,
  value: double.tryParse(raw),
  weight: weight,
  cancelled: cancelled,
);

void main() {
  group('formatGrade', () {
    test('uses + ½ - notation', () {
      expect(formatGrade(7), '7');
      expect(formatGrade(7.25), '7+');
      expect(formatGrade(7.5), '7½');
      expect(formatGrade(7.75), '8-');
      expect(formatGrade(10), '10');
    });

    test('falls back to decimals for other values', () {
      expect(formatGrade(7.1), '7.10');
    });
  });

  group('averages', () {
    test('weighted, ignoring cancelled and non-numeric grades', () {
      final avg = weightedAverage([
        g('8.00'),
        g('6.00', weight: 50),
        g('2.00', cancelled: true),
        g('n.b.'),
        g('4.00', weight: 0),
      ]);
      expect(avg, closeTo((8 * 100 + 6 * 50) / 150, 1e-9));
    });

    test('null without countable grades', () {
      expect(weightedAverage([]), isNull);
      expect(weightedAverage([g('5', cancelled: true)]), isNull);
      expect(overallAverage([null, null]), isNull);
    });

    test('overall is the plain mean of subject averages', () {
      expect(overallAverage([8, null, 6]), 7);
    });

    test('formatAverage', () {
      expect(formatAverage(7.625), '7,63');
      expect(formatAverage(7.625, decimalSeparator: '.'), '7.63');
    });
  });

  test('parses all_subjects', () async {
    final o = GradesOverview.fromJson(
      jsonDecode(await loadFixture('all_subjects.json')),
    );
    expect(o.subjects, hasLength(9));
    final maths = o.subjects.firstWhere((s) => s.id == 4);
    expect(maths.name, 'Mathematik');
    expect(maths.grades, hasLength(3));
    expect(maths.absences, 2);
    // newest first
    expect(maths.grades.first.date!.isAfter(maths.grades.last.date!), isTrue);
    expect(o.serverAverage, 7.62);
    expect(o.subjects.firstWhere((s) => s.id == 10).grades, isEmpty);
  });

  test(
    'parses subject_detail with a cancelled grade and observation',
    () async {
      final d = SubjectDetail.fromJson(
        jsonDecode(await loadFixture('subject_detail_4.json')),
      );
      expect(d.grades, hasLength(4));
      final cancelled = d.grades.singleWhere((g) => g.cancelled);
      expect(cancelled.counts, isFalse);
      expect(cancelled.cancelledAt, isNotNull);
      expect(cancelled.createdBy, contains('Thomas Probe'));
      expect(d.observations.single.type, 'Plus');
      expect(d.observations.single.note, 'Aktive Mitarbeit');
      expect(d.absenceHours, 1);
      expect(
        weightedAverage(d.grades),
        closeTo((5.5 * 100 + 6.25 * 100 + 7 * 50) / 250, 1e-9),
      );
    },
  );

  test('every subject has a detail fixture (demo mode)', () async {
    final o = GradesOverview.fromJson(
      jsonDecode(await loadFixture('all_subjects.json')),
    );
    for (final s in o.subjects) {
      final d = SubjectDetail.fromJson(
        jsonDecode(await loadFixture('subject_detail_${s.id}.json')),
      );
      expect(d.grades.length, s.grades.length + (s.id == 4 ? 1 : 0));
    }
  });

  test('survives malformed input', () {
    expect(GradesOverview.fromJson('nope').subjects, isEmpty);
    final o = GradesOverview.fromJson({
      'subjects': [
        {'subject': 'x'},
        {
          'subject': {'id': 1},
          'grades': [
            {'grade': null},
            {'grade': '7.5', 'weight': 'heavy'},
          ],
        },
      ],
      'averageSemester': '-',
    });
    expect(o.subjects, hasLength(1));
    expect(o.subjects.single.name, '?');
    expect(o.subjects.single.grades.single.weight, 100);
    expect(o.serverAverage, isNull);
    final d = SubjectDetail.fromJson({
      'observations': [
        {'typeName': 'Plus', 'hidden': 1},
      ],
    });
    expect(d.grades, isEmpty);
    expect(d.observations, isEmpty);
  });
}
