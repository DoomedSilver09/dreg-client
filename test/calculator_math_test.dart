import 'package:dreg_client/features/calculator/calculator_math.dart';
import 'package:dreg_client/features/grades/grade_models.dart';
import 'package:flutter_test/flutter_test.dart';

Grade g(double v, int w, {DateTime? date, bool cancelled = false}) =>
    Grade(raw: '$v', value: v, weight: w, date: date, cancelled: cancelled);

void main() {
  // 8 (100 %) and 6 (50 %): average 7.33.
  final grades = [g(8, 100), g(6, 50), g(2, 100, cancelled: true)];

  test('needed grade, rounded up to the next quarter', () {
    expect(
      neededGrade(grades: grades, target: 7.5, weight: 100),
      isA<NeedAtLeast>().having((n) => n.value, 'value', 7.75),
    );
    expect(
      neededGrade(grades: grades, target: 6, weight: 100),
      isA<NeedAtLeast>().having((n) => n.value, 'value', 4),
    );
    // Exactly 7.5 despite floating point noise (7.4 * 250 = 1850.0000…2).
    expect(
      neededGrade(grades: grades, target: 7.4, weight: 100),
      isA<NeedAtLeast>().having((n) => n.value, 'value', 7.5),
    );
  });

  test('already reached and unreachable', () {
    expect(
      neededGrade(grades: grades, target: 4, weight: 100),
      isA<AlreadyReached>(),
    );
    expect(
      neededGrade(grades: grades, target: 9.5, weight: 25),
      isA<Unreachable>(),
    );
    expect(
      neededGrade(grades: grades, target: 7, weight: 0),
      isA<Unreachable>(),
    );
  });

  test('no grades yet: the target itself', () {
    expect(
      neededGrade(grades: const [], target: 7, weight: 100),
      isA<NeedAtLeast>().having((n) => n.value, 'value', 7),
    );
  });

  test('simulated grades count like real ones', () {
    const sims = [SimulatedGrade(id: 0, value: 10, weight: 100)];
    expect(averageWith(grades, sims), closeTo(2100 / 250, 1e-9));
    expect(
      neededGrade(grades: grades, simulated: sims, target: 8.5, weight: 50),
      // (8.5 · 300 − 2100) / 50 = 9
      isA<NeedAtLeast>().having((n) => n.value, 'value', 9),
    );
    expect(averageWith(const [], const []), isNull);
  });

  test('average over time: oldest first, undated and cancelled skipped', () {
    final history = averageOverTime([
      g(8, 100, date: DateTime(2025, 10)),
      g(6, 100, date: DateTime(2025, 9)),
      g(3, 100, date: DateTime(2025, 11), cancelled: true),
      g(9, 100),
    ]);
    expect(history.map((h) => h.grade.value), [6, 8]);
    expect(history.map((h) => h.average), [6, 7]);
  });

  test('grade steps go from 10 to 1 in quarters', () {
    expect(gradeSteps.first, 10);
    expect(gradeSteps.last, 1);
    expect(gradeSteps, hasLength(37));
    expect(gradeSteps, contains(7.75));
  });
}
