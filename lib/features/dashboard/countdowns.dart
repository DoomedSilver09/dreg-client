import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

enum BreakKind { christmas, carnival, easter, summer }

/// Easter Sunday (Gregorian, anonymous algorithm).
DateTime easterSunday(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100;
  final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4, k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = ((h + l - 7 * m + 114) % 31) + 1;
  return DateTime(year, month, day);
}

/// The usual South Tyrolean school year, approximately: starts in early
/// September, first semester until 31 January, breaks at Christmas
/// (from 24 Dec), carnival (the week of Shrove Monday), Easter (from Holy
/// Thursday) and summer (from about 16 June). Schools may differ by a day
/// or two, so the app says "approx." and never uses this for anything but
/// the countdown.
class SchoolYear {
  SchoolYear._(this.start, this.semesterEnd, this.end, this.breaks);

  factory SchoolYear.of(DateTime now) {
    final y =
        now.month >= 9 || (now.month == 6 && now.day >= 16) || now.month > 6
        ? now.year
        : now.year - 1;
    final easter = easterSunday(y + 1);
    return SchoolYear._(
      DateTime(y, 9, 5),
      DateTime(y + 1, 1, 31),
      DateTime(y + 1, 6, 16),
      [
        (kind: BreakKind.christmas, start: DateTime(y, 12, 24)),
        (
          kind: BreakKind.carnival,
          start: easter.subtract(const Duration(days: 48)),
        ),
        (
          kind: BreakKind.easter,
          start: easter.subtract(const Duration(days: 3)),
        ),
        (kind: BreakKind.summer, start: DateTime(y + 1, 6, 16)),
      ],
    );
  }

  final DateTime start;
  final DateTime semesterEnd;
  final DateTime end;
  final List<({BreakKind kind, DateTime start})> breaks;

  /// The next break and how far the time since the previous one has gone.
  ({BreakKind kind, DateTime start, int days, double progress})? nextBreak(
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    var from = start;
    for (final b in breaks) {
      if (!b.start.isBefore(today)) {
        final total = b.start.difference(from).inDays;
        final gone = today.difference(from).inDays;
        return (
          kind: b.kind,
          start: b.start,
          days: b.start.difference(today).inDays,
          progress: total <= 0 ? 1 : (gone / total).clamp(0, 1).toDouble(),
        );
      }
      from = b.start;
    }
    return null;
  }

  /// The next grading deadline (end of a semester).
  ({DateTime date, int days, double progress, int semester}) nextDeadline(
    DateTime now,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final first = !today.isAfter(semesterEnd);
    final from = first ? start : semesterEnd;
    final to = first ? semesterEnd : end;
    final total = to.difference(from).inDays;
    return (
      date: to,
      days: to.difference(today).inDays.clamp(0, 400).toInt(),
      progress: total <= 0
          ? 1
          : (today.difference(from).inDays / total).clamp(0, 1).toDouble(),
      semester: first ? 1 : 2,
    );
  }
}

class CountdownRow extends StatelessWidget {
  const CountdownRow({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = now ?? DateTime.now();
    final year = SchoolYear.of(t);
    final next = year.nextBreak(t);
    final deadline = year.nextDeadline(t);
    final date = DateFormat.yMMMd(l10n.localeName);
    final tiles = [
      if (next != null)
        _Tile(
          icon: Icons.beach_access_outlined,
          title: switch (next.kind) {
            BreakKind.christmas => l10n.breakChristmas,
            BreakKind.carnival => l10n.breakCarnival,
            BreakKind.easter => l10n.breakEaster,
            BreakKind.summer => l10n.breakSummer,
          },
          value: l10n.countdownDays(next.days),
          detail: l10n.countdownFrom(date.format(next.start)),
          progress: next.progress,
        ),
      _Tile(
        icon: Icons.flag_outlined,
        title: l10n.countdownDeadline(deadline.semester),
        value: l10n.countdownDays(deadline.days),
        detail: l10n.countdownOn(date.format(deadline.date)),
        progress: deadline.progress,
      ),
    ];
    return Center(
      key: const Key('countdowns'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              for (final (i, tile) in tiles.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: tile),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.progress,
  });

  final IconData icon;
  final String title;
  final String value;
  final String detail;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.labelLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              detail,
              style: theme.textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 2),
            Text(
              l10n.countdownProgress((progress * 100).round()),
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
