import '../grades/grade_math.dart';
import '../grades/grade_models.dart';

/// Grades go from 1 to 10 in quarter steps (7, 7+, 7½, 8-, 8).
const lowestGrade = 1.0;
const highestGrade = 10.0;

/// All possible grades, best first: 10, 10-, 9½, … 1.
final gradeSteps = [for (var q = 40; q >= 4; q--) q / 4];

/// A grade the user adds to try things out. It only lives in memory and is
/// never sent anywhere.
class SimulatedGrade {
  const SimulatedGrade({
    required this.id,
    required this.value,
    required this.weight,
  });

  final int id;
  final double value;

  /// Percent, like the server's weights (100, 50, 25).
  final int weight;

  Grade toGrade() => Grade(raw: '$value', value: value, weight: weight);
}

/// Weighted average of the real grades plus the simulated ones.
double? averageWith(
  Iterable<Grade> grades,
  Iterable<SimulatedGrade> simulated,
) => weightedAverage([...grades, ...simulated.map((s) => s.toGrade())]);

/// What the next grade must be to reach a target average.
sealed class Needed {
  const Needed();
}

/// At least [value] (rounded up to the next quarter).
class NeedAtLeast extends Needed {
  const NeedAtLeast(this.value);
  final double value;
}

/// Even the lowest grade keeps the average at the target.
class AlreadyReached extends Needed {
  const AlreadyReached();
}

/// Not reachable with one grade of that weight (it would need more than 10).
class Unreachable extends Needed {
  const Unreachable();
}

/// The grade needed in one more test of [weight] percent so that the
/// average of [grades] and [simulated] is at least [target].
Needed neededGrade({
  required Iterable<Grade> grades,
  Iterable<SimulatedGrade> simulated = const [],
  required double target,
  required int weight,
}) {
  if (weight <= 0) return const Unreachable();
  var sum = 0.0;
  var weights = 0;
  for (final g in [...grades, ...simulated.map((s) => s.toGrade())]) {
    if (!g.counts) continue;
    sum += g.value! * g.weight;
    weights += g.weight;
  }
  // (sum + x·weight) / (weights + weight) >= target
  final x = (target * (weights + weight) - sum) / weight;
  // Grades come in quarters; tolerate floating point noise.
  final quarter = (x * 4 - 1e-9).ceil() / 4;
  if (quarter <= lowestGrade) return const AlreadyReached();
  if (quarter > highestGrade) return const Unreachable();
  return NeedAtLeast(quarter);
}

/// Counting grades with a date, oldest first, each with the weighted
/// average of all grades up to and including it.
List<({Grade grade, double average})> averageOverTime(Iterable<Grade> grades) {
  final dated = grades.where((g) => g.counts && g.date != null).toList()
    ..sort((a, b) => a.date!.compareTo(b.date!));
  var sum = 0.0;
  var weights = 0;
  return [
    for (final g in dated)
      (grade: g, average: (sum += g.value! * g.weight) / (weights += g.weight)),
  ];
}
