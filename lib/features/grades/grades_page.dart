import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../shell/page_scaffold.dart';
import '../calculator/calculator_math.dart';
import '../calculator/simulations.dart';
import '../subjects/subject_looks.dart';
import 'grade_math.dart';
import 'grade_insights.dart';
import 'grades_export.dart';
import 'grade_models.dart';
import 'grades_providers.dart';

class GradesPage extends ConsumerWidget {
  const GradesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final semester = ref.watch(selectedSemesterProvider);
    final overview = ref.watch(gradesOverviewProvider(semester));

    return PageScaffold(
      title: l10n.navGrades,
      actions: [
        if (overview.value case final o?)
          PopupMenuButton<ExportFormat>(
            key: const Key('grades.export'),
            tooltip: l10n.exportTooltip,
            icon: const Icon(Icons.ios_share),
            onSelected: (f) =>
                exportGrades(context, ref, o, semester: semester, format: f),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: ExportFormat.pdf,
                child: ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: Text(l10n.exportPdf),
                ),
              ),
              PopupMenuItem(
                value: ExportFormat.csv,
                child: ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: Text(l10n.exportCsv),
                ),
              ),
            ],
          ),
      ],
      body: Column(
        children: [
          const SemesterSwitch(),
          Expanded(
            child: AsyncBody(
              value: overview,
              onRetry: () => ref.invalidate(gradesOverviewProvider(semester)),
              data: (o) => RefreshIndicator(
                onRefresh: () => refreshWithSnack(
                  context,
                  ref.read(gradesOverviewProvider(semester).notifier).refresh,
                ),
                child: _SubjectList(overview: o, semester: semester),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// First or second semester (shared by the grades and calculator pages).
class SemesterSwitch extends ConsumerWidget {
  const SemesterSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: SegmentedButton<int>(
        segments: [
          ButtonSegment(value: 1, label: Text(l10n.semester1)),
          ButtonSegment(value: 2, label: Text(l10n.semester2)),
        ],
        selected: {ref.watch(selectedSemesterProvider)},
        onSelectionChanged: (s) =>
            ref.read(selectedSemesterProvider.notifier).select(s.first),
      ),
    );
  }
}

class _SubjectList extends ConsumerWidget {
  const _SubjectList({required this.overview, required this.semester});

  final GradesOverview overview;
  final int semester;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final allSims = ref.watch(simulationsProvider);
    List<SimulatedGrade> simsOf(SubjectGrades s) =>
        allSims[(semester: semester, subjectId: s.id)] ?? const [];
    final averages = {
      for (final s in overview.subjects) s.id: weightedAverage(s.grades),
    };
    final simulated = {
      for (final s in overview.subjects)
        if (simsOf(s).isNotEmpty) s.id: averageWith(s.grades, simsOf(s)),
    };
    final overall = overallAverage(averages.values);
    final overallSimulated = simulated.isEmpty
        ? null
        : overallAverage([
            for (final s in overview.subjects)
              simulated.containsKey(s.id) ? simulated[s.id] : averages[s.id],
          ]);
    final graded = overview.subjects.where((s) => s.grades.isNotEmpty).length;
    final looks = ref.watch(subjectLooksProvider);
    bool focus(SubjectGrades s) => looks[s.name]?.focus ?? false;
    // Focus subjects first, otherwise the server's order.
    final subjects = [
      ...overview.subjects.where(focus),
      ...overview.subjects.where((s) => !focus(s)),
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        MaxWidth(
          child: Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: ListTile(
              leading: const Icon(Icons.functions),
              title: Text(l10n.gradesOverall),
              subtitle: Text(l10n.gradesSubjectsWithGrades(graded)),
              trailing: AverageBadge(average: overall, large: true),
            ),
          ),
        ),
        GradeInsights(overview: overview),
        if (simulated.isNotEmpty)
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ListTile(
                leading: const Icon(Icons.calculate_outlined),
                title: Text(l10n.gradesOverallSimulated),
                subtitle: Text(
                  l10n.calculatorSimulatedCount(
                    allSims.entries
                        .where((e) => e.key.semester == semester)
                        .fold(0, (n, e) => n + e.value.length),
                  ),
                ),
                trailing: AverageBadge(
                  average: overallSimulated,
                  large: true,
                  simulated: true,
                ),
              ),
            ),
          ),
        if (overview.subjects.isEmpty)
          SizedBox(
            height: 240,
            child: EmptyView(
              icon: Icons.grade_outlined,
              text: l10n.gradesEmpty,
            ),
          ),
        for (final s in subjects)
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                leading: SubjectAvatar(subject: s.name),
                title: Row(
                  children: [
                    Flexible(child: Text(s.name)),
                    if (focus(s)) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.star_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.tertiary,
                        semanticLabel: l10n.subjectFocus,
                      ),
                    ],
                  ],
                ),
                onLongPress: () => editSubjectLook(context, ref, s.name),
                subtitle: s.grades.isEmpty
                    ? Text(l10n.gradesNone)
                    : Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final g in s.grades)
                              if (!g.cancelled) GradeChip(grade: g),
                          ],
                        ),
                      ),
                trailing: simulated.containsKey(s.id)
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AverageBadge(
                            average: simulated[s.id],
                            simulated: true,
                          ),
                          Text(
                            l10n.calculatorSimulated,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      )
                    : AverageBadge(average: averages[s.id]),
                onTap: () => context.push(
                  Uri(
                    path: '/grades/subject/${s.id}',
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

/// A small grade label; lighter for low weights.
class GradeChip extends StatelessWidget {
  const GradeChip({super.key, required this.grade, this.minWidth = 0});

  final Grade grade;

  /// Lines up chips in a list ("7" and "7½" get the same width).
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final failing = (grade.value ?? 10) < 6;
    final bg = failing ? scheme.errorContainer : scheme.secondaryContainer;
    final fg = failing ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    return Container(
      constraints: BoxConstraints(minWidth: minWidth),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: grade.weight < 100 ? bg.withValues(alpha: 0.55) : bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        grade.value == null ? grade.raw : formatGrade(grade.value!),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A subject's or the overall average.
class AverageBadge extends StatelessWidget {
  const AverageBadge({
    super.key,
    required this.average,
    this.large = false,
    this.simulated = false,
  });

  final double? average;
  final bool large;

  /// Includes simulated grades: outlined instead of filled.
  final bool simulated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final avg = average;
    final failing = avg != null && avg < 6;
    final sep = AppLocalizations.of(context).localeName == 'en' ? '.' : ',';
    return Container(
      constraints: BoxConstraints(minWidth: large ? 64 : 52),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: simulated
            ? null
            : failing
            ? scheme.errorContainer
            : scheme.primaryContainer,
        border: simulated
            ? Border.all(color: scheme.tertiary, width: 1.5)
            : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        avg == null ? '–' : formatAverage(avg, decimalSeparator: sep),
        textAlign: TextAlign.center,
        style:
            (large ? theme.textTheme.titleMedium : theme.textTheme.labelLarge)
                ?.copyWith(
                  color: simulated
                      ? scheme.tertiary
                      : failing
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
      ),
    );
  }
}
