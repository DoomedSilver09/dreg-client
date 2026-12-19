import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../grades/grade_math.dart';
import '../grades/grade_models.dart';
import '../grades/grades_providers.dart';
import 'calculator_math.dart';
import 'grade_chart.dart';
import 'simulations.dart';

/// Grade calculator for one subject: chart, simulated grades and
/// "what do I need?". Nothing here is ever sent to the server.
class SubjectCalculatorPage extends ConsumerStatefulWidget {
  const SubjectCalculatorPage({
    super.key,
    required this.subjectId,
    required this.semester,
    this.name,
  });

  final int subjectId;
  final int semester;
  final String? name;

  @override
  ConsumerState<SubjectCalculatorPage> createState() =>
      _SubjectCalculatorPageState();
}

class _SubjectCalculatorPageState extends ConsumerState<SubjectCalculatorPage> {
  double _value = 8;
  int _weight = 100;
  double? _target;
  int _targetWeight = 100;

  SubjectKey get _key =>
      (semester: widget.semester, subjectId: widget.subjectId);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final detail = ref.watch(subjectDetailProvider(_key));
    final sims = ref.watch(
      simulationsProvider.select((m) => m[_key] ?? const <SimulatedGrade>[]),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.name == null
              ? l10n.calculatorTitle
              : '${l10n.calculatorTitle} · ${widget.name}',
        ),
        actions: [
          if (sims.isNotEmpty)
            IconButton(
              tooltip: l10n.calculatorClear,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () =>
                  ref.read(simulationsProvider.notifier).clear(_key),
            ),
        ],
      ),
      body: AsyncBody(
        value: detail,
        onRetry: () => ref.invalidate(subjectDetailProvider(_key)),
        data: (d) => _body(context, d.grades, sims),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    List<Grade> grades,
    List<SimulatedGrade> sims,
  ) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final sep = l10n.localeName == 'en' ? '.' : ',';
    String avgText(double? v) =>
        v == null ? '–' : formatAverage(v, decimalSeparator: sep);

    final current = weightedAverage(grades);
    final withSims = averageWith(grades, sims);
    final weights = {
      100,
      50,
      25,
      for (final g in grades)
        if (g.weight > 0) g.weight,
    }.toList()..sort((a, b) => b.compareTo(a));
    final shownWeights = weights.take(4).toList();
    if (!shownWeights.contains(_weight)) _weight = shownWeights.first;
    if (!shownWeights.contains(_targetWeight)) {
      _targetWeight = shownWeights.first;
    }

    final target =
        _target ??
        (withSims == null
            ? 6.0
            : ((withSims * 4).floor() / 4 + 0.25).clamp(6.0, highestGrade));
    final needed = neededGrade(
      grades: grades,
      simulated: sims,
      target: target,
      weight: _targetWeight,
    );

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    Widget weightPicker(int selected, ValueChanged<int> onChanged) =>
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final w in shownWeights)
              ButtonSegment(value: w, label: Text('$w %')),
          ],
          selected: {selected},
          onSelectionChanged: (s) => setState(() => onChanged(s.first)),
        );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        MaxWidth(
          child: Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _Stat(label: l10n.calculatorCurrent, value: avgText(current)),
                  if (sims.isNotEmpty)
                    _Stat(
                      key: const Key('calculator.withSimulated'),
                      label: l10n.calculatorWithSimulated,
                      value: avgText(withSims),
                      color: theme.colorScheme.tertiary,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (GradeChart.hasData(grades, sims)) ...[
          MaxWidth(child: header(l10n.gradesChart)),
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 16, 16, 12),
                child: GradeChart(grades: grades, simulated: sims),
              ),
            ),
          ),
        ],
        MaxWidth(child: header(l10n.calculatorAddTitle)),
        MaxWidth(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              l10n.calculatorHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        MaxWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownMenu<double>(
                  key: const Key('calculator.grade'),
                  width: 120,
                  label: Text(l10n.calculatorGrade),
                  initialSelection: _value,
                  dropdownMenuEntries: [
                    for (final v in gradeSteps)
                      DropdownMenuEntry(value: v, label: formatGrade(v)),
                  ],
                  onSelected: (v) {
                    if (v != null) setState(() => _value = v);
                  },
                ),
                weightPicker(_weight, (w) => _weight = w),
                FilledButton.tonalIcon(
                  key: const Key('calculator.add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.calculatorAdd),
                  onPressed: () => ref
                      .read(simulationsProvider.notifier)
                      .add(_key, value: _value, weight: _weight),
                ),
              ],
            ),
          ),
        ),
        for (final s in sims)
          MaxWidth(
            child: ListTile(
              leading: SimulatedGradeChip(value: s.value),
              title: Text(l10n.calculatorSimulated),
              subtitle: Text(l10n.gradeWeight(s.weight)),
              trailing: IconButton(
                tooltip: l10n.calculatorRemove,
                icon: const Icon(Icons.close),
                onPressed: () =>
                    ref.read(simulationsProvider.notifier).remove(_key, s.id),
              ),
            ),
          ),
        MaxWidth(child: header(l10n.calculatorNeedTitle)),
        MaxWidth(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.calculatorTarget(avgText(target))),
                Slider(
                  key: const Key('calculator.target'),
                  value: target,
                  min: 4,
                  max: highestGrade,
                  divisions: 24,
                  label: avgText(target),
                  onChanged: (v) => setState(() => _target = v),
                ),
                weightPicker(_targetWeight, (w) => _targetWeight = w),
                const SizedBox(height: 12),
                Text(
                  switch (needed) {
                    NeedAtLeast(:final value) => l10n.calculatorNeed(
                      _targetWeight,
                      formatGrade(value),
                    ),
                    AlreadyReached() => l10n.calculatorAlreadyReached,
                    Unreachable() => l10n.calculatorUnreachable(_targetWeight),
                  },
                  key: const Key('calculator.needed'),
                  style: theme.textTheme.titleMedium,
                ),
                if (needed case NeedAtLeast(:final value))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: Text(l10n.calculatorAddNeeded),
                      onPressed: () => ref
                          .read(simulationsProvider.notifier)
                          .add(_key, value: value, weight: _targetWeight),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A simulated grade: outlined in the tertiary colour, never filled like a
/// real one.
class SimulatedGradeChip extends StatelessWidget {
  const SimulatedGradeChip({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 44),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.tertiary, width: 1.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        formatGrade(value),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: scheme.tertiary, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(color: color),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
