import '../../core/api/json.dart';

/// `justified` of an absence (docs/API.md → Absences).
enum AbsenceStatus {
  notYetJustified,
  justified,
  notJustified,

  /// School event / on behalf of the school.
  forSchool;

  static AbsenceStatus fromJson(Object? v) => switch (asInt(v)) {
    2 => justified,
    3 => notJustified,
    4 => forSchool,
    _ => notYetJustified,
  };
}

/// One lesson (or part of it) missed.
class AbsenceHour {
  const AbsenceHour({
    required this.date,
    required this.hour,
    this.minutes = 50,
    this.cameLate = 0,
    this.leftEarly = 0,
  });

  final DateTime date;
  final int hour;

  /// 50 = the whole lesson.
  final int minutes;

  /// Minutes late at the start / left before the end.
  final int cameLate;
  final int leftEarly;

  bool get whole => minutes >= 50;
}

/// Absent hours with one reason (usually one day).
class AbsenceGroup {
  const AbsenceGroup({
    required this.status,
    required this.hours,
    this.reason,
    this.signature,
    this.signedAt,
    this.note,
  });

  final AbsenceStatus status;
  final List<AbsenceHour> hours;
  final String? reason;

  /// Who justified it (e.g. "Erziehungsberechtigte/r") and when.
  final String? signature;
  final DateTime? signedAt;
  final String? note;

  DateTime? get firstDay => hours.isEmpty ? null : hours.first.date;
  DateTime? get lastDay => hours.isEmpty ? null : hours.last.date;

  static AbsenceGroup? fromJson(Map<String, Object?> j) {
    final hours =
        [
          for (final h in mapsIn(j['group']))
            if ((asDate(h['date']), asInt(h['hour'])) case (
              final date?,
              final hour?,
            ))
              AbsenceHour(
                date: date,
                hour: hour,
                minutes: asInt(h['minutes']) ?? 50,
                cameLate: asInt(h['minutes_begin']) ?? 0,
                leftEarly: asInt(h['minutes_end']) ?? 0,
              ),
        ]..sort((a, b) {
          final d = a.date.compareTo(b.date);
          return d != 0 ? d : a.hour.compareTo(b.hour);
        });
    if (hours.isEmpty) return null;
    return AbsenceGroup(
      status: AbsenceStatus.fromJson(j['justified']),
      hours: hours,
      reason: asText(j['reason']),
      signature: asText(j['reason_signature']),
      signedAt: asDateTime(j['reason_timestamp']),
      note: asText(j['note']),
    );
  }
}

/// Announced in advance (e.g. a doctor's appointment next week).
class FutureAbsence {
  const FutureAbsence({
    required this.start,
    required this.end,
    required this.status,
    this.startHour,
    this.endHour,
    this.reason,
    this.note,
  });

  final DateTime start;
  final DateTime end;
  final int? startHour;
  final int? endHour;
  final AbsenceStatus status;
  final String? reason;
  final String? note;

  static FutureAbsence? fromJson(Map<String, Object?> j) {
    final start = asDate(j['startDate']);
    if (start == null) return null;
    return FutureAbsence(
      start: start,
      end: asDate(j['endDate']) ?? start,
      startHour: asInt(j['startTime']),
      endHour: asInt(j['endTime']),
      status: AbsenceStatus.fromJson(j['justified']),
      reason: asText(j['reason']),
      note: asText(j['note']),
    );
  }
}

class AbsenceStats {
  const AbsenceStats({
    this.total,
    this.forSchool,
    this.percentage,
    this.justified,
    this.notJustified,
    this.delayed,
  });

  final int? total;
  final int? forSchool;
  final double? percentage;
  final int? justified;
  final int? notJustified;
  final int? delayed;

  static AbsenceStats fromJson(Object? json) {
    final j = asMap(json) ?? const {};
    return AbsenceStats(
      total: asInt(j['counter']),
      forSchool: asInt(j['counterForSchool']),
      percentage: asDouble(j['percentage']),
      justified: asInt(j['justified']),
      notJustified: asInt(j['notJustified']),
      delayed: asInt(j['delayed']),
    );
  }
}

class Absences {
  const Absences({
    required this.groups,
    required this.future,
    required this.stats,
    this.canEdit = false,
  });

  /// Newest first.
  final List<AbsenceGroup> groups;

  /// Soonest first.
  final List<FutureAbsence> future;
  final AbsenceStats stats;

  /// The website lets this account justify absences.
  final bool canEdit;

  static Absences fromJson(Object? json) {
    final j = asMap(json) ?? const {};
    return Absences(
      groups: [for (final g in mapsIn(j['absences'])) ?AbsenceGroup.fromJson(g)]
        ..sort((a, b) => b.firstDay!.compareTo(a.firstDay!)),
      future: [
        for (final f in mapsIn(j['futureAbsences'])) ?FutureAbsence.fromJson(f),
      ]..sort((a, b) => a.start.compareTo(b.start)),
      stats: AbsenceStats.fromJson(j['statistics']),
      canEdit: asBool(j['canEdit']) ?? false,
    );
  }
}

/// Lesson numbers as ranges: [1,2,3,5] → [(1,3), (5,5)].
List<(int, int)> hourRanges(Iterable<int> hours) {
  final sorted = hours.toSet().toList()..sort();
  final out = <(int, int)>[];
  for (final h in sorted) {
    if (out.isNotEmpty && out.last.$2 == h - 1) {
      out[out.length - 1] = (out.last.$1, h);
    } else {
      out.add((h, h));
    }
  }
  return out;
}
