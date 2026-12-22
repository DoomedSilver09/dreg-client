import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/json.dart';
import '../../core/links.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../shell/page_scaffold.dart';
import '../subjects/subject_looks.dart';
import 'classbook.dart';

class MaterialEntry {
  const MaterialEntry({required this.title, this.text, this.url});

  final String title;
  final String? text;

  /// Only http(s) links are opened.
  final String? url;

  static MaterialEntry? fromJson(Object? json) {
    final j = asMap(json);
    if (j == null) return null;
    final title =
        asText(j['title']) ??
        asText(j['name']) ??
        asText(j['fileName']) ??
        asText(j['originalName']);
    final url = [j['url'], j['link'], j['href']]
        .map(asText)
        .nonNulls
        .where((u) => u.startsWith('https://') || u.startsWith('http://'))
        .firstOrNull;
    if (title == null && url == null) return null;
    return MaterialEntry(
      title: title ?? url!,
      text:
          asText(j['description']) ?? asText(j['text']) ?? asText(j['content']),
      url: url,
    );
  }
}

class MaterialTopic {
  const MaterialTopic({
    required this.title,
    required this.number,
    required this.entries,
  });

  final String title;
  final int number;
  final List<MaterialEntry> entries;
}

class MaterialCourse {
  const MaterialCourse({
    required this.subject,
    required this.title,
    required this.topics,
  });

  final String subject;
  final String title;
  final List<MaterialTopic> topics;

  /// docs/API.md → Materials.
  static MaterialCourse? fromJson(Object? json, String subject) {
    final j = asMap(json);
    if (j == null) return null;
    final topics = [
      for (final t in mapsIn(j['topics']))
        MaterialTopic(
          title: asText(t['title']) ?? '',
          number: asInt(t['number']) ?? 0,
          entries: [
            for (final e in asList(t['entries'])) ?MaterialEntry.fromJson(e),
          ],
        ),
    ]..sort((a, b) => a.number.compareTo(b.number));
    return MaterialCourse(
      subject: subject,
      title:
          asText(asMap(j['course'])?['title']) ?? asText(j['title']) ?? subject,
      topics: topics,
    );
  }
}

/// One request per subject of the class register (one after another);
/// subjects without a course (empty answer or refused) are skipped.
final materialsProvider = FutureProvider<List<MaterialCourse>>((ref) async {
  final session = ref.watch(sessionProvider);
  if (session == null) return const [];
  final lessons = await ref.watch(classbookProvider.future);
  final pairs = <String, ({int classId, int subjectId, String subject})>{};
  for (final l in lessons) {
    if (l.classId case final c?) {
      if (l.subjectId case final s?) {
        pairs['$c|$s'] = (classId: c, subjectId: s, subject: l.subject);
      }
    }
  }
  final courses = <MaterialCourse>[];
  for (final p
      in pairs.values.toList()
        ..sort((a, b) => a.subject.compareTo(b.subject))) {
    try {
      final r = await session.transport.post('api/courseContent/getCourse', {
        'classId': p.classId,
        'subjectId': p.subjectId,
      });
      if (MaterialCourse.fromJson(r, p.subject) case final c?
          when c.topics.isNotEmpty) {
        courses.add(c);
      }
    } on Object {
      // No course for this subject.
    }
  }
  return courses;
});

class MaterialsPage extends ConsumerWidget {
  const MaterialsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return PageScaffold(
      title: l10n.navMaterials,
      body: AsyncBody(
        value: ref.watch(materialsProvider),
        onRetry: () => ref.invalidate(materialsProvider),
        data: (courses) => RefreshIndicator(
          onRefresh: () => ref.refresh(materialsProvider.future),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (courses.isEmpty)
                SizedBox(
                  height: 260,
                  child: EmptyView(
                    icon: Icons.folder_open_outlined,
                    text: l10n.materialsEmpty,
                  ),
                ),
              for (final c in courses)
                MaxWidth(
                  child: Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: ExpansionTile(
                      leading: SubjectAvatar(subject: c.subject),
                      title: Text(c.subject),
                      subtitle: c.title == c.subject ? null : Text(c.title),
                      children: [
                        for (final t in c.topics) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                t.title,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ),
                          for (final e in t.entries)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                e.url == null
                                    ? Icons.description_outlined
                                    : Icons.link,
                              ),
                              title: Text(e.title),
                              subtitle: e.text == null
                                  ? null
                                  : Text(
                                      e.text!,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              onTap: e.url == null
                                  ? null
                                  : () => openLink(context, e.url!),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
