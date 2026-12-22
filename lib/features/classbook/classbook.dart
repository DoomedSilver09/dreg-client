import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/json.dart';
import '../../core/format.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../shell/page_scaffold.dart';
import '../subjects/subject_looks.dart';

/// One lesson of the class register (docs/API.md → Class register).
class ClassLesson {
  const ClassLesson({
    required this.date,
    required this.hour,
    required this.subject,
    this.toHour,
    this.subjectId,
    this.classId,
    this.className,
    this.teachers = const [],
    this.contents = const [],
    this.homework = const [],
    this.observations = const [],
    this.note,
    this.type,
    this.substitute = false,
  });

  final DateTime date;
  final int hour;
  final int? toHour;
  final String subject;
  final int? subjectId;
  final int? classId;
  final String? className;
  final List<String> teachers;
  final List<String> contents;
  final List<String> homework;
  final List<String> observations;
  final String? note;
  final String? type;
  final bool substitute;

  static String? _name(Object? v) {
    if (v is String) return asText(v);
    final m = asMap(v);
    if (m == null) return null;
    final full = [
      asText(m['firstName']),
      asText(m['lastName']),
    ].nonNulls.join(' ');
    return asText(m['name']) ??
        asText(m['string']) ??
        (full.isEmpty ? null : full);
  }

  static List<String> _names(Object? v) => [
    for (final e in asList(v)) ?_name(e),
  ];

  static ClassLesson? fromJson(Object? json) {
    final j = asMap(json);
    if (j == null) return null;
    final lesson = asMap(j['lesson']) ?? j;
    final date = asDate(lesson['date']) ?? asDateTime(lesson['date']);
    final subject = asMap(lesson['subject']);
    final klass = asMap(lesson['class']) ?? asMap(lesson['schoolClass']);
    if (date == null) return null;
    return ClassLesson(
      date: DateTime(date.year, date.month, date.day),
      hour: asInt(lesson['hour']) ?? 0,
      toHour: asInt(lesson['toHour']),
      subject:
          asText(subject?['name']) ??
          asText(lesson['subjectName']) ??
          asText(lesson['subject']) ??
          '?',
      subjectId: asInt(subject?['id']) ?? asInt(lesson['subjectId']),
      classId: asInt(lesson['classId']) ?? asInt(klass?['id']),
      className: asText(lesson['className']) ?? asText(klass?['name']),
      teachers: _names(lesson['teachers']),
      contents: _names(lesson['lessonContents']),
      homework: [
        for (final h in mapsIn(lesson['homeworkExams']))
          [
            asText(h['homeworkTypeName']) ?? asText(h['typeName']),
            asText(h['name']),
          ].nonNulls.join(': '),
      ].where((s) => s.isNotEmpty).toList(),
      observations: [
        for (final o in mapsIn(lesson['observations']))
          [asText(o['typeName']), asText(o['note'])].nonNulls.join(': '),
      ].where((s) => s.isNotEmpty).toList(),
      note:
          asText(lesson['classComment']) ??
          asText(lesson['note']) ??
          asText(lesson['description']),
      type: asText(lesson['lessonTypeName']),
      substitute: asBool(lesson['isSubstitute']) ?? false,
    );
  }

  /// Newest first.
  static List<ClassLesson> listFrom(Object? json) {
    final raw = json is Map && json['data'] is List ? json['data'] : json;
    return [for (final l in asList(raw)) ?fromJson(l)]..sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : a.hour.compareTo(b.hour);
    });
  }
}

/// The website opens the register page first, then asks for the lessons.
final classbookProvider = FutureProvider<List<ClassLesson>>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null) return const [];
  final t = session.transport;
  try {
    await t.getText(
      'register/student?_=${DateTime.now().millisecondsSinceEpoch}',
    );
  } on Object {
    // Only primes the server; the lessons may still come.
  }
  return ClassLesson.listFrom(await t.post('api/lesson/student'));
});

class ClassbookPage extends ConsumerWidget {
  const ClassbookPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return PageScaffold(
      title: l10n.navClassbook,
      body: AsyncBody(
        value: ref.watch(classbookProvider),
        onRetry: () => ref.invalidate(classbookProvider),
        data: (lessons) => RefreshIndicator(
          onRefresh: () => ref.refresh(classbookProvider.future),
          child: lessons.isEmpty
              ? ListView(
                  children: [
                    SizedBox(
                      height: 260,
                      child: EmptyView(
                        icon: Icons.menu_book_outlined,
                        text: l10n.classbookEmpty,
                      ),
                    ),
                  ],
                )
              : _LessonList(lessons: lessons),
        ),
      ),
    );
  }
}

class _LessonList extends StatelessWidget {
  const _LessonList({required this.lessons});

  final List<ClassLesson> lessons;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final children = <Widget>[];
    DateTime? day;
    for (final l in lessons) {
      if (day == null || !isSameDay(day, l.date)) {
        day = l.date;
        children.add(
          MaxWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                DateFormat.yMMMMEEEEd(l10n.localeName).format(l.date),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        );
      }
      final hours = l.toHour != null && l.toHour != l.hour
          ? '${l.hour}.–${l.toHour}.'
          : '${l.hour}.';
      final lines = [
        [
          hours,
          ...l.teachers,
          ?l.type,
          if (l.substitute) l10n.classbookSubstitute,
        ].join(' · '),
        ...l.contents,
        for (final h in l.homework) '📝 $h',
        for (final o in l.observations) '👁 $o',
        ?l.note,
      ];
      children.add(
        MaxWidth(
          child: Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              leading: SubjectAvatar(subject: l.subject),
              title: Text(l.subject),
              subtitle: Text(lines.join('\n')),
            ),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: children,
    );
  }
}
