import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../grades/grade_math.dart';
import '../grades/grade_models.dart';
import '../grades/grades_page.dart';
import '../grades/grades_providers.dart';
import '../shell/page_scaffold.dart';
import 'calculator_math.dart';
import 'simulations.dart';

/// Grade calculator start page: overall average with and without simulated
/// grades, and every subject to open its calculator.
class CalculatorPage extends ConsumerWidget {
  const CalculatorPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final semester = ref.watch(selectedSemesterProvider);
    final overview = ref.watch(gradesOverviewProvider(semester));
    return PageScaffold(
      title: l10n.navCalculator,
      body: Column(
        children: [
          const SemesterSwitch(),
          Expanded(
            child: AsyncBody(
              value: overview,
              onRetry: () => ref.invalidate(gradesOverviewProvider(semester)),
              data: (o) => _List(overview: o, semester: semester),
            ),
          ),
        ],
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List({required this.overview, required this.semester});

  final GradesOverview overview;
  final int semester;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final all = ref.watch(simulationsProvider);
    List<SimulatedGrade> simsOf(SubjectGrades s) =>
        all[(semester: semester, subjectId: s.id)] ?? const [];
    final real = [for (final s in overview.subjects) weightedAverage(s.grades)];
    final withSims = [
      for (final s in overview.subjects) averageWith(s.grades, simsOf(s)),
    ];
    final anySims = overview.subjects.any((s) => simsOf(s).isNotEmpty);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        MaxWidth(
          child: Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.functions),
                  title: Text(l10n.gradesOverall),
                  trailing: AverageBadge(
                    average: overallAverage(real),
                    large: true,
                  ),
                ),
                if (anySims)
                  ListTile(
                    leading: const Icon(Icons.calculate_outlined),
                    title: Text(l10n.gradesOverallSimulated),
                    trailing: AverageBadge(
                      key: const Key('calculator.overallSimulated'),
                      average: overallAverage(withSims),
                      large: true,
                      simulated: true,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    l10n.calculatorHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (overview.subjects.isEmpty)
          SizedBox(
            height: 240,
            child: EmptyView(
              icon: Icons.calculate_outlined,
              text: l10n.gradesEmpty,
            ),
          ),
        for (final (i, s) in overview.subjects.indexed)
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                title: Text(s.name),
                subtitle: Text(
                  simsOf(s).isNotEmpty
                      ? l10n.calculatorSimulatedCount(simsOf(s).length)
                      : l10n.gradesCount(
                          s.grades.where((g) => g.counts).length,
                        ),
                ),
                trailing: AverageBadge(
                  average: simsOf(s).isEmpty ? real[i] : withSims[i],
                  simulated: simsOf(s).isNotEmpty,
                ),
                onTap: () => context.push(
                  Uri(
                    path: '/grades/subject/${s.id}/calculator',
                    queryParameters: {'semester': '$semester', 'name': s.name},
                  ).toString(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
