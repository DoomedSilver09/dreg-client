import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../subjects/subject_looks.dart';
import 'dashboard_models.dart';
import 'dashboard_providers.dart';

/// Something to study today for an upcoming test.
class StudyTask {
  const StudyTask({
    required this.subject,
    required this.title,
    required this.daysLeft,
    required this.focus,
  });

  final String subject;
  final String title;
  final int daysLeft;
  final bool focus;
}

/// Spreads the study for each open test of the next [horizon] days:
/// 3 days and 1 day before it, focus subjects also 5 and 2 days before.
/// Purely local; nothing is sent.
List<StudyTask> studyPlan(
  List<DashboardDay> upcoming,
  Map<String, SubjectLook> looks,
  DateTime now, {
  int horizon = 7,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final tasks = <StudyTask>[];
  for (final day in upcoming) {
    final d = DateTime(day.date.year, day.date.month, day.date.day);
    final left = d.difference(today).inDays;
    if (left < 1 || left > horizon) continue;
    for (final i in day.items) {
      if (!i.isTest || i.checked) continue;
      final subject = i.subject ?? i.title;
      final focus = looks[subject]?.focus ?? false;
      final days = focus ? const {5, 3, 2, 1} : const {3, 1};
      if (days.contains(left)) {
        tasks.add(
          StudyTask(
            subject: subject,
            title: i.title,
            daysLeft: left,
            focus: focus,
          ),
        );
      }
    }
  }
  tasks.sort((a, b) {
    final c = a.daysLeft.compareTo(b.daysLeft);
    return c != 0 ? c : (b.focus ? 1 : 0) - (a.focus ? 1 : 0);
  });
  return tasks;
}

/// "Study today" on the overview; hidden when there is nothing.
class StudyPlanCard extends ConsumerWidget {
  const StudyPlanCard({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(dashboardProvider(true)).value;
    if (days == null) return const SizedBox.shrink();
    final tasks = studyPlan(
      days,
      ref.watch(subjectLooksProvider),
      now ?? DateTime.now(),
    );
    if (tasks.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Card(
          key: const Key('studyPlan'),
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.school_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.studyPlanTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                for (final t in tasks.take(4))
                  ListTile(
                    dense: true,
                    leading: SubjectAvatar(subject: t.subject, radius: 16),
                    title: Text(t.subject),
                    subtitle: Text(l10n.studyPlanItem(t.title, t.daysLeft)),
                    trailing: t.focus
                        ? Icon(
                            Icons.star_rounded,
                            color: theme.colorScheme.tertiary,
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
