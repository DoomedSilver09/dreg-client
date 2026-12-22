import '../../core/api/json.dart';

/// One grade. [value] is null for grades that are not numbers.
class Grade {
  const Grade({
    this.id,
    required this.raw,
    required this.value,
    required this.weight,
    this.date,
    this.type,
    this.name,
    this.description,
    this.createdBy,
    this.createdAt,
    this.cancelled = false,
    this.cancelledAt,
    this.semester,
  });

  final int? id;

  /// As sent by the server, e.g. `"7.25"`.
  final String raw;
  final double? value;

  /// Percent, e.g. 100, 50, 25.
  final int weight;
  final DateTime? date;

  /// e.g. "Schularbeit", "Mündliche Prüfung".
  final String? type;
  final String? name;
  final String? description;

  /// e.g. "Von Anna Beispiel am 2025-10-08 eingetragen".
  final String? createdBy;

  /// When the teacher entered the grade (`createdTimeStamp`).
  final DateTime? createdAt;
  final bool cancelled;
  final DateTime? cancelledAt;
  final int? semester;

  /// Counts towards averages.
  bool get counts => !cancelled && value != null && weight > 0;

  static Grade? fromJson(Map<String, Object?> j) {
    final raw = asText(j['grade']);
    if (raw == null) return null;
    return Grade(
      id: asInt(j['id']),
      raw: raw,
      value: asDouble(raw),
      weight: asInt(j['weight']) ?? 100,
      date: asDate(j['date']),
      type: asText(j['typeName']) ?? asText(j['type']),
      name: asText(j['name']),
      description: asText(j['description']),
      createdBy: asText(j['created']),
      createdAt: entryTime(j),
      cancelled: asBool(j['cancelled']) ?? false,
      cancelledAt: asDateTime(j['cancelledTimeStamp']),
      semester: asInt(j['semester']),
    );
  }
}

/// A teacher's note without a grade ("Plus", "Hausaufgabe vergessen", …).
class Observation {
  const Observation({
    required this.type,
    this.note,
    this.date,
    this.createdBy,
    this.createdAt,
    this.cancelled = false,
  });

  final String type;
  final String? note;
  final DateTime? date;
  final String? createdBy;

  /// When the teacher entered it.
  final DateTime? createdAt;
  final bool cancelled;

  static Observation? fromJson(Map<String, Object?> j) {
    if (asBool(j['hidden']) ?? false) return null;
    return Observation(
      type: asText(j['typeName']) ?? '',
      note: asText(j['note']),
      date: asDate(j['date']),
      createdBy: asText(j['created']),
      createdAt: entryTime(j),
      cancelled: asBool(j['cancelled']) ?? false,
    );
  }
}

/// One subject in `api/student/all_subjects`.
class SubjectGrades {
  const SubjectGrades({
    required this.id,
    required this.name,
    required this.grades,
    this.absences = 0,
    this.observationCount = 0,
  });

  final int id;
  final String name;
  final List<Grade> grades;
  final int absences;
  final int observationCount;

  static SubjectGrades? fromJson(Map<String, Object?> j) {
    final subject = asMap(j['subject']);
    final id = asInt(subject?['id']) ?? asInt(j['subjectId']);
    if (id == null) return null;
    return SubjectGrades(
      id: id,
      name: asText(subject?['name']) ?? '?',
      grades: mapsIn(
        j['grades'],
      ).map(Grade.fromJson).whereType<Grade>().toList()..sort(_newestFirst),
      absences: asInt(j['absences']) ?? 0,
      observationCount: asInt(j['countObservations']) ?? 0,
    );
  }
}

class GradesOverview {
  const GradesOverview({required this.subjects, this.serverAverage});

  final List<SubjectGrades> subjects;

  /// Overall average as computed by the server, if it sent a number.
  final double? serverAverage;

  static GradesOverview fromJson(Object? json) {
    final m = asMap(json);
    return GradesOverview(
      subjects: mapsIn(m?['subjects'])
          .map(SubjectGrades.fromJson)
          .whereType<SubjectGrades>()
          .toList(),
      serverAverage: asDouble(m?['averageSemester']),
    );
  }
}

/// `api/student/subject_detail`: everything about one subject, including
/// cancelled grades.
class SubjectDetail {
  const SubjectDetail({
    required this.grades,
    required this.observations,
    required this.absenceHours,
  });

  final List<Grade> grades;
  final List<Observation> observations;
  final int absenceHours;

  static SubjectDetail fromJson(Object? json) {
    final m = asMap(json);
    return SubjectDetail(
      grades: mapsIn(
        m?['grades'],
      ).map(Grade.fromJson).whereType<Grade>().toList()..sort(_newestFirst),
      observations: mapsIn(m?['observations'])
          .map(Observation.fromJson)
          .whereType<Observation>()
          .toList(),
      absenceHours: asList(m?['absences']).length,
    );
  }
}

int _newestFirst(Grade a, Grade b) =>
    (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0));
