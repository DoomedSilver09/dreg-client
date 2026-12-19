/// Shifting the dates inside fixture JSON, so demo data looks current.
library;

final _isoDate = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b');

/// Returns a deep copy of [json] where every `yyyy-MM-dd` found in a string
/// value or map key is moved by [days] days. Times after the date are kept.
Object? shiftDates(Object? json, int days) {
  if (days == 0) return json;
  String shift(String s) => s.replaceAllMapped(_isoDate, (m) {
    final date = DateTime.utc(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
    ).add(Duration(days: days));
    return isoDate(date);
  });
  return switch (json) {
    String s => shift(s),
    List l => [for (final e in l) shiftDates(e, days)],
    Map m => {
      for (final e in m.entries)
        (e.key is String ? shift(e.key as String) : e.key): shiftDates(
          e.value,
          days,
        ),
    },
    _ => json,
  };
}

/// `yyyy-MM-dd` of [d], ignoring its time and time zone.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Monday of the week containing [d], as a UTC date without time.
DateTime mondayOf(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

/// The school week to show first: this week from Monday to Friday, next
/// week on Saturday and Sunday.
DateTime currentSchoolWeek(DateTime now) => mondayOf(
  // Calendar days, not 48 hours, so a DST switch cannot move Friday night.
  DateTime.utc(now.year, now.month, now.day).add(const Duration(days: 2)),
);
