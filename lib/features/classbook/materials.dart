import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:material_ui/material_ui.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/api/api_transport.dart';
import '../../core/api/json.dart';
import '../../core/db/offline_data.dart';
import '../../core/preferences.dart';
import '../../core/links.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../messages/attachments.dart';
import '../messages/message_page.dart' show fileIcon;
import '../messages/messages_models.dart';
import '../shell/page_scaffold.dart';
import '../subjects/subject_looks.dart';
import 'classbook.dart';

class MaterialEntry {
  const MaterialEntry({
    required this.title,
    this.text,
    this.url,
    this.id,
    this.courseContentId,
    this.file,
    this.fileName,
  });

  final String title;
  final String? text;

  /// Only http(s) links are opened.
  final String? url;

  /// For files: the entry and its course, the server's file key and the
  /// name it was uploaded with.
  final int? id;
  final int? courseContentId;
  final String? file;
  final String? fileName;

  bool get isFile =>
      url == null &&
      id != null &&
      courseContentId != null &&
      (file != null || fileName != null);

  /// The name to save it under.
  String get saveName => fileName ?? file ?? title;

  static MaterialEntry? fromJson(Object? json, {int? courseId}) {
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
    final fileName = asText(j['originalName']) ?? asText(j['fileName']);
    final file = asText(j['file']);
    final isLink = asText(j['type']) == 'link';
    if (title == null && url == null && fileName == null) return null;
    return MaterialEntry(
      title: title ?? fileName ?? url!,
      text:
          asText(j['description']) ?? asText(j['text']) ?? asText(j['content']),
      url: url,
      id: isLink ? null : asInt(j['id']),
      courseContentId: asInt(j['courseContentId']) ?? courseId,
      file: isLink ? null : file,
      fileName: isLink ? null : fileName,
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
            for (final e in asList(t['entries']))
              ?MaterialEntry.fromJson(e, courseId: asInt(j['id'])),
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

/// Where a material file could come from. Not confirmed with a capture
/// (docs/API.md → Course materials): the first follows the server's other
/// `…SubmissionDownloadEntry` downloads, the rest are what other clients
/// try. At most these few GETs, once per tap; the one that works is
/// remembered for the account, so later files need one request.
List<(String, Map<String, Object?>)> materialDownloads(MaterialEntry e) => [
  (
    'api/courseContent/courseContentDownloadEntry',
    {'parentId': e.courseContentId, 'submissionId': e.id},
  ),
  (
    'api/courseContent/courseContentDownloadEntry',
    {'courseContentId': e.courseContentId, 'entryId': e.id},
  ),
  (
    'api/courseContent/downloadEntry',
    {'courseContentId': e.courseContentId, 'entryId': e.id},
  ),
  ('courseContent/downloadEntry', {'course': e.courseContentId, 'entry': e.id}),
  if (e.file case final f?) ('api/courseContent/downloadFile', {'file': f}),
];

/// An error page or JSON error instead of a file.
bool looksLikeError(Uint8List bytes) {
  if (bytes.isEmpty) return true;
  final head = utf8
      .decode(bytes.take(200).toList(), allowMalformed: true)
      .trimLeft()
      .toLowerCase();
  if (head.startsWith('<!doctype html') || head.startsWith('<html')) {
    return true;
  }
  if (head.startsWith('{') && bytes.length < 4000) {
    try {
      final j = jsonDecode(utf8.decode(bytes));
      return j is Map && (j.containsKey('error') || j['success'] == false);
    } on Object {
      return false;
    }
  }
  return false;
}

class MaterialDownloadFailed implements Exception {
  const MaterialDownloadFailed();
}

/// Downloads [e] into the app's private cache unless it is already there.
Future<File> fetchMaterial(
  T Function<T>(ProviderListenable<T>) read,
  MaterialEntry e,
) async {
  final session = read(sessionProvider);
  if (session == null || !e.isFile) throw const MaterialDownloadFailed();
  final dir = await attachmentsDir(
    read(attachmentsRootProvider),
    session.account.id,
  );
  final file = File(
    '${dir.path}${Platform.pathSeparator}'
    'course_${e.courseContentId}_${e.id}_${safeFileName(e.saveName)}',
  );
  if (await file.exists() && await file.length() > 0) return file;

  final prefs = read(sharedPreferencesProvider);
  final key = 'materials.downloadVia.${session.account.id}';
  final options = materialDownloads(e);
  final known = prefs.getInt(key);
  final order = [
    if (known != null && known >= 0 && known < options.length) known,
    for (var i = 0; i < options.length; i++)
      if (i != known) i,
  ];
  for (final i in order) {
    final (path, query) = options[i];
    final Uint8List bytes;
    try {
      bytes = await session.transport.download(path, query);
    } on SessionExpiredException {
      rethrow;
    } on NetworkException {
      rethrow;
    } on ApiException {
      continue; // 404/403/500: not this one.
    }
    if (looksLikeError(bytes)) continue;
    if (known != i) await prefs.setInt(key, i);
    await file.parent.create(recursive: true);
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    return part.rename(file.path);
  }
  throw const MaterialDownloadFailed();
}

class _MaterialFileTile extends ConsumerStatefulWidget {
  const _MaterialFileTile(this.entry);

  final MaterialEntry entry;

  @override
  ConsumerState<_MaterialFileTile> createState() => _MaterialFileTileState();
}

class _MaterialFileTileState extends ConsumerState<_MaterialFileTile> {
  bool _busy = false;

  Future<void> _run(bool save) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final actions = ref.read(fileActionsProvider);
    setState(() => _busy = true);
    try {
      final file = await fetchMaterial(ref.read, widget.entry);
      if (save) {
        final saved = await actions.saveOrShare(file, widget.entry.saveName);
        if (saved != null) {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.fileSaved(saved))),
          );
        }
      } else if (!await actions.open(file)) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.fileOpenFailed)));
      }
    } on MaterialDownloadFailed {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.materialsDownloadFailed)),
      );
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(describeError(l10n, e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final e = widget.entry;
    return ListTile(
      key: Key('material.${e.id}'),
      dense: true,
      leading: _busy
          ? const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(fileIcon(e.saveName)),
      title: Text(e.title),
      subtitle: Text(
        [if (e.fileName != e.title) ?e.fileName, ?e.text].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: _busy ? null : () => _run(false),
      trailing: IconButton(
        icon: const Icon(Icons.download_outlined),
        tooltip: l10n.attachmentSave,
        onPressed: _busy ? null : () => _run(true),
      ),
    );
  }
}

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
                            if (e.isFile)
                              _MaterialFileTile(e)
                            else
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
