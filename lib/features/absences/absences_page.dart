import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/links.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../shell/page_scaffold.dart';
import 'absences_models.dart';
import 'absences_providers.dart';

class AbsencesPage extends ConsumerWidget {
  const AbsencesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PageScaffold(
      title: l10n.navAbsences,
      body: AsyncBody(
        value: ref.watch(absencesProvider),
        onRetry: () => ref.invalidate(absencesProvider),
        data: (a) => RefreshIndicator(
          onRefresh: () => refreshWithSnack(
            context,
            ref.read(absencesProvider.notifier).refresh,
          ),
          child: _AbsenceList(absences: a),
        ),
      ),
    );
  }
}

class _AbsenceList extends ConsumerWidget {
  const _AbsenceList({required this.absences});

  final Absences absences;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    final open = absences.groups.any(
      (g) => g.status == AbsenceStatus.notYetJustified,
    );
    final host = ref.watch(sessionProvider)?.account.host;
    return ListView(
      children: [
        MaxWidth(child: _Stats(stats: absences.stats)),
        if (absences.future.isNotEmpty) ...[
          MaxWidth(child: header(l10n.absencesAnnounced)),
          for (final f in absences.future)
            MaxWidth(child: _FutureCard(absence: f)),
        ],
        MaxWidth(child: header(l10n.navAbsences)),
        if (absences.groups.isEmpty)
          SizedBox(
            height: 200,
            child: EmptyView(
              icon: Icons.event_available_outlined,
              text: l10n.absencesEmpty,
            ),
          ),
        for (final g in absences.groups) MaxWidth(child: _GroupCard(group: g)),
        if (open && absences.canEdit && host != null)
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.absencesJustifyHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.open_in_browser),
                    label: Text(l10n.openInBrowser),
                    onPressed: () => openLink(context, '$host/v2/'),
                  ),
                ],
              ),
            ),
          )
        else
          const SizedBox(height: 24),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.stats});

  final AbsenceStats stats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pct = stats.percentage;
    final tiles = [
      (l10n.absencesStatTotal, stats.total?.toString()),
      (
        l10n.absencesStatPercentage,
        pct == null
            ? null
            : '${NumberFormat.decimalPattern(l10n.localeName).format(pct)} %',
      ),
      (l10n.absencesStatDelayed, stats.delayed?.toString()),
      (l10n.absencesStatJustified, stats.justified?.toString()),
      (l10n.absencesStatNotJustified, stats.notJustified?.toString()),
      (l10n.absencesStatForSchool, stats.forSchool?.toString()),
    ].where((t) => t.$2 != null).toList();
    if (tiles.isEmpty) return const SizedBox.shrink();
    final scheme = theme.colorScheme;
    final pie = [
      (stats.justified, scheme.primary, l10n.absencesStatJustified),
      (stats.notJustified, scheme.error, l10n.absencesStatNotJustified),
      (stats.forSchool, scheme.tertiary, l10n.absencesStatForSchool),
    ].where((p) => (p.$1 ?? 0) > 0).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card.filled(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (context, c) {
                  final perRow = c.maxWidth >= 560 ? 6 : 3;
                  final w = c.maxWidth / perRow;
                  return Wrap(
                    runSpacing: 12,
                    children: [
                      for (final (label, value) in tiles)
                        SizedBox(
                          width: w,
                          child: Column(
                            children: [
                              Text(
                                value!,
                                style: theme.textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (pie.length > 1) ...[
                const SizedBox(height: 12),
                SizedBox(
                  key: const Key('absences.pie'),
                  height: 140,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 120,
                        child: PieChart(
                          PieChartData(
                            centerSpaceRadius: 28,
                            sectionsSpace: 2,
                            sections: [
                              for (final (n, color, _) in pie)
                                PieChartSectionData(
                                  value: n!.toDouble(),
                                  color: color,
                                  radius: 36,
                                  title: '$n',
                                  titleStyle: theme.textTheme.labelMedium
                                      ?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Flexible(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final (_, color, label) in pie)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.circle, size: 12, color: color),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        label,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String absenceStatusText(AppLocalizations l10n, AbsenceStatus s) => switch (s) {
  AbsenceStatus.justified => l10n.absenceJustified,
  AbsenceStatus.forSchool => l10n.absenceForSchool,
  AbsenceStatus.notJustified => l10n.absenceNotJustified,
  AbsenceStatus.notYetJustified => l10n.absenceNotYetJustified,
};

/// "1.–6. Stunde", "1., 3. Stunde" in the user's language.
String hoursText(AppLocalizations l10n, Iterable<int> hours) {
  final ranges = hourRanges(hours);
  if (ranges.length == 1 && ranges.first.$1 == ranges.first.$2) {
    return l10n.absenceHour(ranges.first.$1);
  }
  return [
    for (final (a, b) in ranges)
      a == b ? l10n.absenceHour(a) : l10n.absenceHourRange(a, b),
  ].join(', ');
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final AbsenceStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = Theme.of(context).colorScheme;
    final (text, bg, fg) = switch (status) {
      AbsenceStatus.justified => (
        l10n.absenceJustified,
        s.primaryContainer,
        s.onPrimaryContainer,
      ),
      AbsenceStatus.forSchool => (
        l10n.absenceForSchool,
        s.secondaryContainer,
        s.onSecondaryContainer,
      ),
      AbsenceStatus.notJustified => (
        l10n.absenceNotJustified,
        s.errorContainer,
        s.onErrorContainer,
      ),
      AbsenceStatus.notYetJustified => (
        l10n.absenceNotYetJustified,
        s.tertiaryContainer,
        s.onTertiaryContainer,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final AbsenceGroup group;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final first = group.firstDay!;
    final last = group.lastDay!;
    final days = isSameDay(first, last)
        ? longDate(l10n, first)
        : '${shortDate(l10n, first)} – ${shortDate(l10n, last)}';
    final partial = [
      for (final h in group.hours)
        if (!h.whole) ...[
          if (h.cameLate > 0) l10n.absenceLate(h.hour, h.cameLate),
          if (h.leftEarly > 0) l10n.absenceLeftEarly(h.hour, h.leftEarly),
        ],
    ];
    final whole = [
      for (final h in group.hours)
        if (h.whole) h.hour,
    ];
    final what = [
      if (whole.isNotEmpty) hoursText(l10n, whole),
      ...partial,
    ].join(' · ');
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Card.outlined(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(days, style: theme.textTheme.titleMedium)),
                const SizedBox(width: 8),
                _StatusChip(status: group.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(what),
            if (group.reason != null) Text(group.reason!, style: muted),
            if (group.note != null) Text(group.note!, style: muted),
            if (group.signature != null || group.signedAt != null)
              Text(
                l10n.absenceSigned(
                  group.signature ?? '–',
                  group.signedAt == null
                      ? '–'
                      : dayAndTime(l10n, group.signedAt!),
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FutureCard extends StatelessWidget {
  const _FutureCard({required this.absence});

  final FutureAbsence absence;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final a = absence;
    final days = isSameDay(a.start, a.end)
        ? longDate(l10n, a.start)
        : '${shortDate(l10n, a.start)} – ${shortDate(l10n, a.end)}';
    final hours = switch ((a.startHour, a.endHour)) {
      (final s?, final e?) when e > s => l10n.absenceHourRange(s, e),
      (final s?, _) => l10n.absenceHour(s),
      _ => null,
    };
    return Card.outlined(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(days, style: theme.textTheme.titleMedium)),
                const SizedBox(width: 8),
                _StatusChip(status: a.status),
              ],
            ),
            if (hours != null) ...[const SizedBox(height: 4), Text(hours)],
            for (final t in {?a.reason, ?a.note})
              Text(
                t,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
