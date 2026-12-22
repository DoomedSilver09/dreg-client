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

/// "Heute, 14:05", "Gestern, 09:10" or "18.12., 14:05".
String dayAndTime(AppLocalizations l10n, DateTime t, {DateTime? now}) {
  final diff = _day(t).difference(_day(now ?? DateTime.now())).inDays;
  final time = DateFormat.Hm(l10n.localeName).format(t);
  final day = switch (diff) {
    0 => l10n.today,
    -1 => l10n.yesterday,
    _ => DateFormat.MEd(l10n.localeName).format(t),
  };
  return '$day, $time';
}

/// "Freitag, 6. November", with the year only if it is not this year.
String longDate(AppLocalizations l10n, DateTime d, {DateTime? now}) =>
    (d.year == (now ?? DateTime.now()).year
            ? DateFormat.MMMMEEEEd(l10n.localeName)
            : DateFormat.yMMMMEEEEd(l10n.localeName))
        .format(d);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
