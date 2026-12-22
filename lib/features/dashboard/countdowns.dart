import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/preferences.dart';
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
  SchoolYear._(
    this.start,
    this.semesterEnd,
    this.end,
    this.breaks, {
    this.gradesClose1,
    this.gradesClose2,
  });

  /// [close] are the dates the user set for "grades close" (null: the end
  /// of each semester). Dates outside this school year are ignored.
  factory SchoolYear.of(
    DateTime now, {
    GradesClose close = const (null, null),
  }) {
    final y =
        now.month >= 9 || (now.month == 6 && now.day >= 16) || now.month > 6
        ? now.year
        : now.year - 1;
    final easter = easterSunday(y + 1);
    final start = DateTime(y, 9, 1), last = DateTime(y + 1, 7, 31);
    DateTime? inYear(DateTime? d) =>
        d == null || d.isBefore(start) || d.isAfter(last) ? null : d;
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
      gradesClose1: inYear(close.$1),
      gradesClose2: inYear(close.$2),
    );
  }

  final DateTime? gradesClose1;
  final DateTime? gradesClose2;

  /// When grades close in [semester] (1 or 2).
  DateTime closes(int semester) =>
      semester == 1 ? gradesClose1 ?? semesterEnd : gradesClose2 ?? end;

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
    final first = !today.isAfter(closes(1));
    final from = first ? start : closes(1);
    final to = first ? closes(1) : closes(2);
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

typedef GradesClose = (DateTime?, DateTime?);

/// "Grades close" dates the user set (per device), semester 1 and 2.
class GradesCloseController extends Notifier<GradesClose> {
  static const _keys = ['countdown.gradesClose1', 'countdown.gradesClose2'];

  @override
  GradesClose build() {
    final p = ref.watch(sharedPreferencesProvider);
    DateTime? read(String k) => DateTime.tryParse(p.getString(k) ?? '');
    return (read(_keys[0]), read(_keys[1]));
  }

  /// null: back to the end of the semester.
  Future<void> set(int semester, DateTime? date) async {
    final p = ref.read(sharedPreferencesProvider);
    final key = _keys[semester - 1];
    if (date == null) {
      await p.remove(key);
    } else {
      final d = DateTime(date.year, date.month, date.day);
      await p.setString(key, d.toIso8601String().substring(0, 10));
    }
    ref.invalidateSelf();
  }
}

final gradesCloseProvider =
    NotifierProvider<GradesCloseController, GradesClose>(
      GradesCloseController.new,
    );

Future<void> editGradesClose(
  BuildContext context,
  WidgetRef ref,
  SchoolYear year,
  int semester,
) async {
  final l10n = AppLocalizations.of(context);
  final custom = semester == 1 ? year.gradesClose1 : year.gradesClose2;
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(l10n.countdownDeadline(semester))),
          ListTile(
            key: const Key('gradesClose.pick'),
            leading: const Icon(Icons.edit_calendar_outlined),
            title: Text(l10n.gradesClosePick),
            onTap: () => Navigator.pop(context, 'pick'),
          ),
          if (custom != null)
            ListTile(
              key: const Key('gradesClose.reset'),
              leading: const Icon(Icons.restart_alt),
              title: Text(l10n.gradesCloseReset),
              onTap: () => Navigator.pop(context, 'reset'),
            ),
        ],
      ),
    ),
  );
  if (choice == 'reset') {
    await ref.read(gradesCloseProvider.notifier).set(semester, null);
  } else if (choice == 'pick' && context.mounted) {
    final picked = await showDatePicker(
      context: context,
      initialDate: year.closes(semester),
      firstDate: year.start,
      lastDate: DateTime(year.end.year, 7, 31),
      helpText: l10n.countdownDeadline(semester),
    );
    if (picked != null) {
      await ref.read(gradesCloseProvider.notifier).set(semester, picked);
    }
  }
}

class CountdownRow extends ConsumerWidget {
  const CountdownRow({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final t = now ?? DateTime.now();
    final year = SchoolYear.of(t, close: ref.watch(gradesCloseProvider));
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
        key: const Key('countdown.deadline'),
        icon: Icons.flag_outlined,
        title: l10n.countdownDeadline(deadline.semester),
        value: l10n.countdownDays(deadline.days),
        // A date the user set is exact, the default only approximate.
        detail:
            (deadline.semester == 1 ? year.gradesClose1 : year.gradesClose2) ==
                null
            ? l10n.countdownOn(date.format(deadline.date))
            : date.format(deadline.date),
        progress: deadline.progress,
        onTap: () => editGradesClose(context, ref, year, deadline.semester),
        tooltip: l10n.gradesCloseEdit,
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
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.progress,
    this.onTap,
    this.tooltip,
  });

  final VoidCallback? onTap;
  final String? tooltip;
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
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                  if (onTap != null)
                    Icon(
                      Icons.edit_outlined,
                      size: 16,
                      semanticLabel: tooltip,
                      color: theme.colorScheme.onSurfaceVariant,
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
      ),
    );
  }
}
