import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../shell/page_scaffold.dart';
import 'grade_math.dart';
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 1, label: Text(l10n.semester1)),
                ButtonSegment(value: 2, label: Text(l10n.semester2)),
              ],
              selected: {semester},
              onSelectionChanged: (s) =>
                  ref.read(selectedSemesterProvider.notifier).select(s.first),
            ),
          ),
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

class _SubjectList extends StatelessWidget {
  const _SubjectList({required this.overview, required this.semester});

  final GradesOverview overview;
  final int semester;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final averages = {
      for (final s in overview.subjects) s.id: weightedAverage(s.grades),
    };
    final overall = overallAverage(averages.values);
    final graded = overview.subjects.where((s) => s.grades.isNotEmpty).length;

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
              trailing: _AverageBadge(average: overall, large: true),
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
        for (final s in overview.subjects)
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                title: Text(s.name),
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
                trailing: _AverageBadge(average: averages[s.id]),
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
        style: TextStyle(color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _AverageBadge extends StatelessWidget {
  const _AverageBadge({required this.average, this.large = false});

  final double? average;
  final bool large;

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
        color: failing ? scheme.errorContainer : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        avg == null ? '–' : formatAverage(avg, decimalSeparator: sep),
        textAlign: TextAlign.center,
        style:
            (large ? theme.textTheme.titleMedium : theme.textTheme.labelLarge)
                ?.copyWith(
                  color: failing
                      ? scheme.onErrorContainer
                      : scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
      ),
    );
  }
}
