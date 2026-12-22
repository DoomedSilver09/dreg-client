import '../../core/api/json.dart';

/// What kind of entry a dashboard item is (`type` in the JSON).
enum DashboardItemType {
  /// Test or homework a teacher entered for the class.
  gradeGroup,

  /// Homework given in a lesson.
  lessonHomework,

  /// The student's own reminder (can be deleted).
  reminder,

  /// A new grade.
  grade,

  /// A teacher's observation.
  observation,

  unknown;

  static DashboardItemType parse(String? type) => switch (type) {
    'gradeGroup' => gradeGroup,
    'lessonHomework' => lessonHomework,
    'homework' => reminder,
    'grade' => grade,
    'observation' => observation,
    _ => unknown,
  };

  /// The value the server expects back in `toggle_reminder`.
  String get wireName => switch (this) {
    reminder => 'homework',
    _ => name,
  };
}

class DashboardItem {
  const DashboardItem({
    required this.id,
    required this.type,
    required this.title,
    this.subtitle,
    this.subject,
    this.warning = false,
    this.checkable = false,
    this.checked = false,
    this.deletable = false,
    this.deadline,
    this.grade,
    this.homeworkKind,
    this.enteredAt,
  });

  final int id;
  final DashboardItemType type;
  final String title;
  final String? subtitle;

  /// Subject name (`label`).
  final String? subject;

  /// Highlighted by the server (tests, exams).
  final bool warning;
  final bool checkable;
  final bool checked;
  final bool deletable;
  final DateTime? deadline;

  /// For [DashboardItemType.grade]: the raw grade, e.g. `"8.50"`.
  final String? grade;

  /// For [DashboardItemType.gradeGroup]: 0 = test, >0 = kinds of homework.
  final int? homeworkKind;

  /// When the teacher entered it, if the server says (it usually doesn't
  /// for homework and tests; then the app shows when it first saw it).
  final DateTime? enteredAt;

  bool get isTest =>
      type == DashboardItemType.gradeGroup && (homeworkKind ?? 0) == 0;

  DashboardItem copyWith({bool? checked}) => DashboardItem(
    id: id,
    type: type,
    title: title,
    subtitle: subtitle,
    subject: subject,
    warning: warning,
    checkable: checkable,
    checked: checked ?? this.checked,
    deletable: deletable,
    deadline: deadline,
    grade: grade,
    homeworkKind: homeworkKind,
    enteredAt: enteredAt,
  );

  static DashboardItem? fromJson(Map<String, Object?> j) {
    final id = asInt(j['id']);
    if (id == null) return null;
    final type = DashboardItemType.parse(asString(j['type']));
    return DashboardItem(
      id: id,
      type: type,
      title: asText(j['title']) ?? '',
      subtitle: asText(j['subtitle']),
      subject: asText(j['label']),
      warning: asBool(j['warning']) ?? false,
      checkable: asBool(j['checkable']) ?? false,
      checked: asBool(j['checked']) ?? false,
      deletable: asBool(j['deleteable']) ?? type == DashboardItemType.reminder,
      deadline: asDateTime(j['deadline']),
      grade: asText(j['grade']),
      homeworkKind: asInt(j['homework']),
      enteredAt: entryTime(j),
    );
  }
}

class DashboardDay {
  const DashboardDay({required this.date, required this.items});

  final DateTime date;
  final List<DashboardItem> items;

  DashboardDay copyWith({List<DashboardItem>? items}) =>
      DashboardDay(date: date, items: items ?? this.items);

  /// Parses `api/student/dashboard/dashboard`. Days without a valid date and
  /// items without an id are dropped.
  static List<DashboardDay> listFromJson(Object? json) => [
    for (final d in mapsIn(json))
      if (asDate(d['date']) case final date?)
        DashboardDay(
          date: date,
          items: mapsIn(d['items'])
              .map(DashboardItem.fromJson)
              .whereType<DashboardItem>()
              .toList(),
        ),
  ];
}
