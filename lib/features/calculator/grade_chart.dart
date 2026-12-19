import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../grades/grade_math.dart';
import '../grades/grade_models.dart';
import 'calculator_math.dart';

/// Grades over time (dots) with the running weighted average (line).
/// Simulated grades follow after the last real one, hollow and dashed.
class GradeChart extends StatelessWidget {
  const GradeChart({
    super.key,
    required this.grades,
    this.simulated = const [],
  });

  final List<Grade> grades;
  final List<SimulatedGrade> simulated;

  static const _simulatedStep = 7.0; // days between simulated points

  /// Whether there is anything to draw.
  static bool hasData(
    Iterable<Grade> grades, [
    Iterable<Object?> sim = const [],
  ]) => sim.isNotEmpty || grades.any((g) => g.counts && g.date != null);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final sep = l10n.localeName == 'en' ? '.' : ',';
    final history = averageOverTime(grades);
    final first = history.isEmpty ? DateTime.now() : history.first.grade.date!;
    double xOf(DateTime d) => d.difference(first).inHours / 24;

    final real = [
      for (final h in history) FlSpot(xOf(h.grade.date!), h.grade.value!),
    ];
    final realAvg = [
      for (final h in history) FlSpot(xOf(h.grade.date!), h.average),
    ];
    final lastX = real.isEmpty ? 0.0 : real.last.x;

    // Simulated grades, and how the average would continue.
    final sim = <FlSpot>[];
    final simAvg = <FlSpot>[if (realAvg.isNotEmpty) realAvg.last];
    for (var i = 0; i < simulated.length; i++) {
      final x = lastX + (i + 1) * _simulatedStep;
      sim.add(FlSpot(x, simulated[i].value));
      final avg = averageWith(grades, simulated.take(i + 1));
      if (avg != null) simAvg.add(FlSpot(x, avg));
    }

    final values = [...real, ...sim].map((s) => s.y);
    final minY = math.max(
      lowestGrade,
      (values.fold(6.0, math.min) - 1).floorToDouble(),
    );
    final maxX = math.max(1.0, sim.isEmpty ? lastX : sim.last.x);

    FlDotPainter dot(Color fill, Color stroke) => FlDotCirclePainter(
      radius: 4,
      color: fill,
      strokeColor: stroke,
      strokeWidth: 2,
    );

    final bars = [
      // 0: average so far
      LineChartBarData(
        spots: realAvg,
        color: scheme.primary,
        barWidth: 2.5,
        isCurved: false,
        dotData: const FlDotData(show: false),
      ),
      // 1: grades
      LineChartBarData(
        spots: real,
        color: Colors.transparent,
        barWidth: 0,
        dotData: FlDotData(
          getDotPainter: (spot, _, _, _) =>
              dot(spot.y < 6 ? scheme.error : scheme.secondary, scheme.surface),
        ),
      ),
      // 2: average with simulated grades
      LineChartBarData(
        spots: simAvg.length > 1 ? simAvg : const [],
        color: scheme.tertiary,
        barWidth: 2,
        dashArray: const [5, 4],
        dotData: const FlDotData(show: false),
      ),
      // 3: simulated grades
      LineChartBarData(
        spots: sim,
        color: Colors.transparent,
        barWidth: 0,
        dotData: FlDotData(
          getDotPainter: (_, _, _, _) => dot(scheme.surface, scheme.tertiary),
        ),
      ),
    ];

    final dateLabel = DateFormat.Md(l10n.localeName);
    final textStyle = Theme.of(context).textTheme.bodySmall;

    return Semantics(
      label: l10n.gradesChartSemantics(
        history.length,
        history.isEmpty
            ? '–'
            : formatAverage(history.last.average, decimalSeparator: sep),
      ),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: -maxX * 0.03,
                maxX: maxX * 1.03,
                minY: minY,
                maxY: highestGrade,
                lineBarsData: bars,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: 1,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                    strokeWidth: 1,
                  ),
                ),
                extraLinesData: ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: 6,
                      color: scheme.error.withValues(alpha: 0.6),
                      strokeWidth: 1,
                      dashArray: const [4, 4],
                    ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text('${v.round()}', style: textStyle),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: real.isNotEmpty,
                      reservedSize: 24,
                      interval: math.max(1, lastX / 3),
                      getTitlesWidget: (v, meta) => v < 0 || v > lastX + 0.5
                          ? const SizedBox.shrink()
                          : SideTitleWidget(
                              meta: meta,
                              child: Text(
                                dateLabel.format(
                                  first.add(Duration(hours: (v * 24).round())),
                                ),
                                style: textStyle,
                              ),
                            ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.inverseSurface,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(switch (s.barIndex) {
                          0 ||
                          2 => 'Ø ${formatAverage(s.y, decimalSeparator: sep)}',
                          1 =>
                            '${formatGrade(s.y)} · ${dateLabel.format(history[s.spotIndex].grade.date!)}',
                          _ =>
                            '${formatGrade(s.y)} · ${l10n.calculatorSimulated}',
                        }, TextStyle(color: scheme.onInverseSurface)),
                    ],
                  ),
                ),
              ),
              duration: Duration.zero,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _Legend(
                symbol: _Dot(fill: scheme.secondary, stroke: scheme.secondary),
                text: l10n.navGrades,
              ),
              _Legend(
                symbol: Container(width: 16, height: 3, color: scheme.primary),
                text: l10n.gradesAverage,
              ),
              if (sim.isNotEmpty)
                _Legend(
                  symbol: _Dot(fill: scheme.surface, stroke: scheme.tertiary),
                  text: l10n.calculatorSimulated,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.symbol, required this.text});

  final Widget symbol;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      symbol,
      const SizedBox(width: 6),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _Dot extends StatelessWidget {
  const _Dot({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: fill,
      shape: BoxShape.circle,
      border: Border.all(color: stroke, width: 2),
    ),
  );
}
