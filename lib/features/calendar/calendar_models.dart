import '../../core/api/json.dart';

/// A test or homework attached to a lesson.
class LessonTask {
  const LessonTask({required this.name, this.typeName, this.isTest = false});

  final String name;
  final String? typeName;
  final bool isTest;

  static LessonTask? fromExam(Map<String, Object?> j) {
    final name = asText(j['name']) ?? asText(j['typeName']);
    if (name == null) return null;
    return LessonTask(
      name: name,
      typeName: asText(j['typeName']),
      isTest: (asInt(j['homework']) ?? 0) == 0,
    );
  }

  static LessonTask? fromContent(Map<String, Object?> j) {
    final name = asText(j['name']);
    if (name == null) return null;
    return LessonTask(name: name, typeName: asText(j['typeName']));
  }
}

class Lesson {
  const Lesson({
    required this.fromHour,
    required this.toHour,
    required this.subject,
    this.start,
    this.end,
    this.teachers = const [],
    this.rooms = const [],
    this.exams = const [],
    this.contents = const [],
    this.homework = const [],
    this.note,
  });

  /// Lesson numbers, e.g. 3–4 for a double lesson.
  final int fromHour;
  final int toHour;
  final String subject;

  /// Minutes after midnight.
  final int? start;
  final int? end;
  final List<String> teachers;
  final List<String> rooms;

  /// Tests and homework due in this lesson.
  final List<LessonTask> exams;

  /// What was done in the lesson.
  final List<LessonTask> contents;

  /// Homework given in the lesson.
  final List<LessonTask> homework;
  final String? note;

  bool get hasTest => exams.any((e) => e.isTest);

  static int? _minutes(Object? timeObject) {
    final t = asMap(timeObject);
    final h = asInt(t?['h']);
    final m = asInt(t?['m']);
    return h == null || m == null ? null : h * 60 + m;
  }

  static Lesson? fromJson(Map<String, Object?> j) {
    final from = asInt(j['hour']);
    if (from == null) return null;
    final linked = mapsIn(j['linkedHours']).toList();
    final contents = mapsIn(j['lessonContents']).toList();
    return Lesson(
      fromHour: from,
      toHour: asInt(j['toHour']) ?? from,
      subject: asText(asMap(j['subject'])?['name']) ?? '?',
      start: _minutes(j['timeStartObject']),
      // Double lessons: the last linked hour has the real end time.
      end: _minutes(
        linked.isEmpty ? j['timeEndObject'] : linked.last['timeEndObject'],
      ),
      teachers: [
        for (final t in mapsIn(j['teachers']))
          [asText(t['firstName']), asText(t['lastName'])].nonNulls.join(' '),
      ].where((t) => t.isNotEmpty).toList(),
      rooms: [for (final r in mapsIn(j['rooms'])) ?asText(r['name'])],
      exams: mapsIn(j['homeworkExams'])
          .map(LessonTask.fromExam)
          .whereType<LessonTask>()
          .toList(),
      contents: contents
          .where((c) => (asInt(c['homework']) ?? 0) == 0)
          .map(LessonTask.fromContent)
          .whereType<LessonTask>()
          .toList(),
      homework: contents
          .where((c) => (asInt(c['homework']) ?? 0) != 0)
          .map(LessonTask.fromContent)
          .whereType<LessonTask>()
          .toList(),
      note: asText(j['note']) ?? asText(j['description']),
    );
  }
}

class CalendarDay {
  const CalendarDay({required this.date, required this.lessons});

  final DateTime date;
  final List<Lesson> lessons;
}

/// `api/calendar/student` for one week, days sorted, lessons by hour.
class CalendarWeek {
  const CalendarWeek(this.days);

  final List<CalendarDay> days;

  /// Response shape: `{date: {?: {?: {hour: {isLesson, lesson}}}}}`. The two
  /// middle levels have always held a single entry (docs/API.md).
  static CalendarWeek fromJson(Object? json) {
    final days = <CalendarDay>[];
    final byDate = asMap(json) ?? const {};
    for (final MapEntry(key: key, value: value) in byDate.entries) {
      final date = asDate(key);
      if (date == null) continue;
      final hours = _innermost(value);
      final lessons = <Lesson>[];
      for (final entry in hours.values.map(asMap).nonNulls) {
        if ((asInt(entry['isLesson']) ?? 0) == 0) continue;
        final lesson = asMap(entry['lesson']);
        if (lesson == null) continue;
        if (Lesson.fromJson(lesson) case final l?) lessons.add(l);
      }
      lessons.sort((a, b) => a.fromHour.compareTo(b.fromHour));
      days.add(CalendarDay(date: date, lessons: lessons));
    }
    days.sort((a, b) => a.date.compareTo(b.date));
    return CalendarWeek(days);
  }

  /// Walks down single-entry maps until reaching the map of hours (whose
  /// values have `isLesson`).
  static Map<String, Object?> _innermost(Object? value) {
    var m = asMap(value) ?? const <String, Object?>{};
    for (var depth = 0; depth < 4; depth++) {
      final looksLikeHours = m.values
          .map(asMap)
          .nonNulls
          .any((e) => e.containsKey('isLesson') || e.containsKey('lesson'));
      if (looksLikeHours || m.isEmpty) return m;
      // Merge all children: robust if a middle level ever has more entries.
      m = {for (final child in m.values.map(asMap).nonNulls) ...child};
    }
    return m;
  }
}
