import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../dashboard/dashboard_models.dart';
import '../dashboard/dashboard_providers.dart';
import '../subjects/subject_looks.dart';

typedef DatedTest = ({DateTime date, DashboardItem item});

/// Tests from the overview data, upcoming (soonest first) and past (newest
/// first).
({List<DatedTest> upcoming, List<DatedTest> past}) splitTests(
  Iterable<DashboardDay> days,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final seen = <String>{};
  final all = <DatedTest>[
    for (final d in days)
      for (final i in d.items)
        if (i.isTest && seen.add('${i.type.name}:${i.id}'))
          (date: d.date, item: i),
  ];
  final upcoming = all.where((t) => !t.date.isBefore(today)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final past = all.where((t) => t.date.isBefore(today)).toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  return (upcoming: upcoming, past: past);
}

class TestsList extends ConsumerWidget {
  const TestsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final future = ref.watch(dashboardProvider(true)).value ?? const [];
    final past = ref.watch(dashboardProvider(false)).value ?? const [];
    final split = splitTests([...future, ...past], DateTime.now());
    final date = DateFormat.yMMMEd(l10n.localeName);
    Widget section(String title, List<DatedTest> tests) => MaxWidth(
      child: Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                '$title  ${tests.length}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (tests.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Text(l10n.testsNone),
              ),
            for (final t in tests)
              ListTile(
                leading: SubjectAvatar(subject: t.item.subject ?? t.item.title),
                title: Text(t.item.subtitle ?? t.item.title),
                subtitle: Text(
                  [
                    t.item.subject,
                    t.item.title,
                    date.format(t.date),
                  ].nonNulls.join(' · '),
                ),
              ),
          ],
        ),
      ),
    );
    return ListView(
      key: const Key('calendar.tests'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        section(l10n.testsUpcoming, split.upcoming),
        section(l10n.testsPast, split.past),
      ],
    );
  }
}
