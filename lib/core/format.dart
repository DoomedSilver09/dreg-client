import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// "Heute", "Morgen", "Gestern" or e.g. "Freitag, 18. Dezember".
String dayHeading(AppLocalizations l10n, DateTime day, {DateTime? now}) {
  final diff = _day(day).difference(_day(now ?? DateTime.now())).inDays;
  final date = DateFormat.MMMMEEEEd(l10n.localeName).format(day);
  return switch (diff) {
    0 => '${l10n.today} · $date',
    1 => '${l10n.tomorrow} · $date',
    -1 => '${l10n.yesterday} · $date',
    _ => date,
  };
}

/// e.g. "18.12.2026" in German, "18/12/2026" in Italian.
String shortDate(AppLocalizations l10n, DateTime d) =>
    DateFormat.yMd(l10n.localeName).format(d);

/// Minutes after midnight → "07:50".
String clockTime(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
