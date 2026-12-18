import 'grade_models.dart';

/// Weighted average of the grades that count (not cancelled, numeric,
/// weight > 0), or null if there are none.
double? weightedAverage(Iterable<Grade> grades) {
  var sum = 0.0;
  var weights = 0;
  for (final g in grades) {
    if (!g.counts) continue;
    sum += g.value! * g.weight;
    weights += g.weight;
  }
  return weights == 0 ? null : sum / weights;
}

/// Plain average of the subject averages (how report cards are averaged).
double? overallAverage(Iterable<double?> subjectAverages) {
  final values = subjectAverages.whereType<double>().toList();
  if (values.isEmpty) return null;
  return values.reduce((a, b) => a + b) / values.length;
}

/// South Tyrolean notation: 7.25 → "7+", 7.5 → "7½", 7.75 → "8-", 7 → "7".
/// Other values fall back to a decimal number.
String formatGrade(double value) {
  final whole = value.floor();
  final frac = ((value - whole) * 100).round();
  return switch (frac) {
    0 => '$whole',
    25 => '$whole+',
    50 => '$whole½',
    75 => '${whole + 1}-',
    100 => '${whole + 1}',
    _ => value.toStringAsFixed(2),
  };
}

/// An average with two decimals, using [decimalSeparator].
String formatAverage(double value, {String decimalSeparator = ','}) =>
    value.toStringAsFixed(2).replaceAll('.', decimalSeparator);
