import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets/entry_time.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../calculator/grade_chart.dart';
import 'grade_math.dart';
import '../subjects/subject_looks.dart';
import 'grade_models.dart';
import 'grades_page.dart';
import 'grades_providers.dart';

/// All grades (including cancelled ones) and observations of one subject.
class SubjectPage extends ConsumerWidget {
  const SubjectPage({
    super.key,
    required this.subjectId,
    required this.semester,
    this.name,
  });

  final int subjectId;
  final int semester;
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final key = (semester: semester, subjectId: subjectId);
    final detail = ref.watch(subjectDetailProvider(key));
    return Scaffold(
      appBar: AppBar(
        title: Text(name ?? l10n.navGrades),
        actions: [
          if (name case final n?)
            IconButton(
              key: const Key('subject.look'),
              tooltip: l10n.subjectCustomize,
              icon: const Icon(Icons.palette_outlined),
              onPressed: () => editSubjectLook(context, ref, n),
            ),
          IconButton(
            tooltip: l10n.calculatorTitle,
            icon: const Icon(Icons.calculate_outlined),
            onPressed: () => context.push(
              Uri(
                path: '/grades/subject/$subjectId/calculator',
                queryParameters: {'semester': '$semester', 'name': ?name},
              ).toString(),
            ),
          ),
        ],
      ),
      body: AsyncBody(
        value: detail,
        onRetry: () => ref.invalidate(subjectDetailProvider(key)),
        data: (d) => RefreshIndicator(
          onRefresh: () => refreshWithSnack(
            context,
            ref.read(subjectDetailProvider(key).notifier).refresh,
          ),
          child: _DetailList(detail: d),
        ),
      ),
    );
  }
}

class _DetailList extends StatelessWidget {
  const _DetailList({required this.detail});

  final SubjectDetail detail;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final avg = weightedAverage(detail.grades);
    final sep = l10n.localeName == 'en' ? '.' : ',';

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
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
                  _Stat(
                    label: l10n.gradesAverage,
                    value: avg == null
                        ? '–'
                        : formatAverage(avg, decimalSeparator: sep),
                  ),
                  _Stat(
                    label: l10n.navGrades,
                    value: '${detail.grades.where((g) => g.counts).length}',
                  ),
                  _Stat(
                    label: l10n.gradesAbsenceHours,
                    value: '${detail.absenceHours}',
                  ),
                ],
              ),
            ),
          ),
        ),
        if (GradeChart.hasData(detail.grades)) ...[
          MaxWidth(child: header(l10n.gradesChart)),
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 16, 16, 12),
                child: GradeChart(grades: detail.grades),
              ),
            ),
          ),
        ],
        MaxWidth(child: header(l10n.navGrades)),
        if (detail.grades.isEmpty)
          MaxWidth(child: ListTile(title: Text(l10n.gradesNone))),
        for (final g in detail.grades)
          MaxWidth(
            child: ListTile(
              leading: GradeChip(grade: g, minWidth: 44),
              title: Text(
                g.name ?? g.type ?? '',
                style: g.cancelled
                    ? const TextStyle(decoration: TextDecoration.lineThrough)
                    : null,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    [
                      if (g.date != null) shortDate(l10n, g.date!),
                      if (g.type != null && g.type != g.name) g.type!,
                      l10n.gradeWeight(g.weight),
                      if (g.cancelled) l10n.gradeCancelled,
                    ].join(' · '),
                  ),
                  EntryTime(entered: g.createdAt),
                ],
              ),
              onTap: () => _showGrade(context, g),
            ),
          ),
        if (detail.observations.isNotEmpty) ...[
          MaxWidth(child: header(l10n.gradesObservations)),
          for (final o in detail.observations)
            MaxWidth(
              child: ListTile(
                leading: const Icon(Icons.visibility_outlined),
                title: Text(o.type),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      [
                        if (o.date != null) shortDate(l10n, o.date!),
                        ?o.note,
                      ].join(' · '),
                    ),
                    EntryTime(entered: o.createdAt),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }

  void _showGrade(BuildContext context, Grade g) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GradeChip(grade: g),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      g.name ?? g.type ?? '',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (g.type != null) _Line(l10n.gradeType, g.type!),
              if (g.date != null)
                _Line(l10n.gradeDate, shortDate(l10n, g.date!)),
              _Line(l10n.gradeWeightLabel, '${g.weight} %'),
              if (g.description != null && g.description != g.name)
                _Line(l10n.gradeDescription, g.description!),
              if (g.createdAt != null)
                _Line(l10n.gradeEnteredAt, dayAndTime(l10n, g.createdAt!)),
              if (g.createdBy != null) _Line(l10n.gradeEntered, g.createdBy!),
              if (g.cancelled)
                _Line(
                  l10n.gradeCancelled,
                  g.cancelledAt == null ? '' : shortDate(l10n, g.cancelledAt!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(value, style: theme.textTheme.headlineSmall),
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

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
