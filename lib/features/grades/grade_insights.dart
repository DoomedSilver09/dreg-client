import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../subjects/subject_looks.dart';
import 'grade_math.dart';
import 'grade_models.dart';

enum Trend { rising, falling, steady }

/// What the report card would probably show: every subject's average
/// rounded to a whole grade (½ rounds up), then averaged.
double? reportCardAverage(GradesOverview o) => overallAverage([
  for (final s in o.subjects)
    if (weightedAverage(s.grades) case final a?) (a + 0.0001).roundToDouble(),
]);

/// Overall average now compared with [days] ago.
Trend trendOf(GradesOverview o, DateTime now, {int days = 30}) {
  final cut = now.subtract(Duration(days: days));
  final before = overallAverage([
    for (final s in o.subjects)
      weightedAverage(
        s.grades.where((g) => g.date != null && g.date!.isBefore(cut)),
      ),
  ]);
  final current = overallAverage([
    for (final s in o.subjects) weightedAverage(s.grades),
  ]);
  if (before == null || current == null) return Trend.steady;
  final d = current - before;
  return d > 0.05
      ? Trend.rising
      : d < -0.05
      ? Trend.falling
      : Trend.steady;
}

SubjectGrades? strongestSubject(GradesOverview o) {
  SubjectGrades? best;
  double? bestAvg;
  for (final s in o.subjects) {
    final a = weightedAverage(s.grades);
    if (a != null && (bestAvg == null || a > bestAvg)) {
      best = s;
      bestAvg = a;
    }
  }
  return best;
}

/// Running weighted average per subject over time.
List<({DateTime date, double average})> runningAverage(SubjectGrades s) {
  final dated = s.grades.where((g) => g.counts && g.date != null).toList()
    ..sort((a, b) => a.date!.compareTo(b.date!));
  final out = <({DateTime date, double average})>[];
  for (var i = 0; i < dated.length; i++) {
    out.add((
      date: dated[i].date!,
      average: weightedAverage(dated.take(i + 1))!,
    ));
  }
  return out;
}

class GradeInsights extends ConsumerWidget {
  const GradeInsights({super.key, required this.overview, this.now});

  final GradesOverview overview;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final fmt = NumberFormat('0.00', l10n.localeName);
    final report = reportCardAverage(overview);
    final trend = trendOf(overview, now ?? DateTime.now());
    final best = strongestSubject(overview);
    if (report == null) return const SizedBox.shrink();
    final looks = ref.watch(subjectLooksProvider);
    final series = [
      for (final (i, s) in overview.subjects.indexed)
        if (runningAverage(s) case final pts when pts.length >= 2)
          (
            name: s.name,
            color: Color(
              looks[s.name]?.color ??
                  SubjectLook.palette[i % SubjectLook.palette.length],
            ),
            points: pts,
          ),
    ];
    double x(DateTime d) =>
        d.millisecondsSinceEpoch / Duration.millisecondsPerDay;
    return MaxWidth(
      child: Card(
        key: const Key('grades.insights'),
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  _Fact(
                    label: l10n.gradesReportAverage,
                    value: fmt.format(report),
                  ),
                  _Fact(
                    label: l10n.gradesTrend,
                    value: switch (trend) {
                      Trend.rising => '↗ ${l10n.trendRising}',
                      Trend.falling => '↘ ${l10n.trendFalling}',
                      Trend.steady => '→ ${l10n.trendSteady}',
                    },
                  ),
                  if (best != null)
                    _Fact(
                      label: l10n.gradesStrongest,
                      value:
                          '${best.name} · ${fmt.format(weightedAverage(best.grades))}',
                    ),
                ],
              ),
              if (series.isNotEmpty) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 180,
                  child: LineChart(
                    LineChartData(
                      minY: 3,
                      maxY: 10,
                      gridData: const FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: 1,
                      ),
                      borderData: FlBorderData(show: false),
                      lineTouchData: const LineTouchData(enabled: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        bottomTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (v, m) => Text(
                              '${v.round()}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                      lineBarsData: [
                        for (final s in series)
                          LineChartBarData(
                            spots: [
                              for (final p in s.points)
                                FlSpot(x(p.date), p.average),
                            ],
                            color: s.color,
                            barWidth: 2,
                            dotData: const FlDotData(show: false),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    for (final s in series)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 10, color: s.color),
                          const SizedBox(width: 4),
                          Text(s.name, style: theme.textTheme.labelSmall),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
