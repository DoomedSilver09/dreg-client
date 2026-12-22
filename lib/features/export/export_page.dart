import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/api/date_shift.dart';
import '../../core/platform.dart';
import '../../core/widgets/async_body.dart';
import '../../l10n/app_localizations.dart';
import '../absences/absences_page.dart';
import '../absences/absences_providers.dart';
import '../auth/session.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/tests_list.dart';
import '../dashboard/dashboard_models.dart';
import '../dashboard/dashboard_providers.dart';
import '../grades/grade_math.dart';
import '../grades/grades_export.dart';
import '../grades/grades_providers.dart';
import '../messages/attachments.dart';
import '../messages/messages_providers.dart';
import '../shell/page_scaffold.dart';

enum ExportPart { grades, absences, tests, homework, timetable, messages }

class ExportSection {
  const ExportSection(this.title, this.header, this.rows);

  final String title;
  final List<String> header;
  final List<List<String>> rows;
}

String _cell(String? s) {
  final v = (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  return v.contains(RegExp('[;"\n]')) ? '"${v.replaceAll('"', '""')}"' : v;
}

String sectionsCsv(List<ExportSection> sections) => [
  for (final s in sections)
    [
      _cell(s.title),
      s.header.map(_cell).join(';'),
      for (final r in s.rows) r.map(_cell).join(';'),
    ].join('\r\n'),
].join('\r\n\r\n');

Future<Uint8List> sectionsPdf(
  List<ExportSection> sections,
  String title,
  String footer,
) {
  final doc = pw.Document(title: title);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '$footer  ${c.pageNumber}/${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      ),
      build: (c) => [
        pw.Text(
          title,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        for (final s in sections) ...[
          pw.SizedBox(height: 16),
          pw.Text(
            s.title,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          if (s.rows.isEmpty)
            pw.Text('–')
          else
            pw.TableHelper.fromTextArray(
              headers: s.header,
              data: s.rows,
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
        ],
      ],
    ),
  );
  return doc.save();
}

/// Tests and homework as an iCalendar file (all-day events), for importing
/// into any calendar app. No permission needed.
String testsIcs(
  Iterable<({DateTime date, DashboardItem item})> items,
  DateTime now,
) {
  String d(DateTime t) => DateFormat('yyyyMMdd').format(t);
  String esc(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll('\n', r'\n');
  final stamp = '${DateFormat("yyyyMMdd'T'HHmmss").format(now.toUtc())}Z';
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//dreg-client//DE',
    'CALSCALE:GREGORIAN',
    for (final (:date, :item) in items) ...[
      'BEGIN:VEVENT',
      'UID:dreg-${item.type.name}-${item.id}@dreg-client',
      'DTSTAMP:$stamp',
      'DTSTART;VALUE=DATE:${d(date)}',
      'DTEND;VALUE=DATE:${d(date.add(const Duration(days: 1)))}',
      'SUMMARY:${esc([item.subject, item.title].nonNulls.join(': '))}',
      if (item.subtitle case final s?) 'DESCRIPTION:${esc(s)}',
      'END:VEVENT',
    ],
    'END:VCALENDAR',
  ].join('\r\n');
}

class ExportPage extends ConsumerStatefulWidget {
  const ExportPage({super.key});

  @override
  ConsumerState<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends ConsumerState<ExportPage> {
  final _parts = {ExportPart.grades};
  ExportFormat _format = ExportFormat.pdf;
  bool _busy = false;

  Future<List<ExportSection>> _sections(AppLocalizations l10n) async {
    final date = DateFormat('dd.MM.yyyy');
    final out = <ExportSection>[];
    Future<void> add(
      ExportPart p,
      Future<ExportSection> Function() load,
    ) async {
      if (!_parts.contains(p)) return;
      try {
        out.add(await load());
      } on Object {
        // Not loaded (offline): left out, the snack bar says so.
      }
    }

    await add(ExportPart.grades, () async {
      final o = await ref.read(
        gradesOverviewProvider(ref.read(selectedSemesterProvider)).future,
      );
      return ExportSection(
        l10n.navGrades,
        [
          l10n.exportSubject,
          l10n.exportDate,
          l10n.exportType,
          l10n.exportGrade,
          l10n.exportWeight,
          l10n.exportDescription,
        ],
        [
          for (final s in o.subjects)
            for (final g in s.grades)
              if (!g.cancelled)
                [
                  s.name,
                  g.date == null ? '' : date.format(g.date!),
                  g.type ?? '',
                  g.value == null ? g.raw : formatGrade(g.value!),
                  '${g.weight} %',
                  [g.name, g.description].nonNulls.join(' – '),
                ],
        ],
      );
    });
    await add(ExportPart.absences, () async {
      final a = await ref.read(absencesProvider.future);
      return ExportSection(
        l10n.navAbsences,
        [
          l10n.exportDate,
          l10n.exportHours,
          l10n.exportStatus,
          l10n.exportReason,
        ],
        [
          for (final g in a.groups)
            if (g.hours.isNotEmpty)
              [
                date.format(g.hours.first.date),
                hoursText(l10n, g.hours.map((h) => h.hour)),
                absenceStatusText(l10n, g.status),
                g.reason ?? '',
              ],
        ],
      );
    });
    Future<List<DashboardDay>> both() async => [
      ...await ref.read(dashboardProvider(false).future),
      ...await ref.read(dashboardProvider(true).future),
    ];
    await add(ExportPart.tests, () async {
      final t = splitTests(await both(), DateTime.now());
      return ExportSection(
        l10n.testsTab,
        [l10n.exportDate, l10n.exportSubject, l10n.exportDescription],
        [
          for (final x in [...t.past.reversed, ...t.upcoming])
            [
              date.format(x.date),
              x.item.subject ?? '',
              [x.item.title, x.item.subtitle].nonNulls.join(' – '),
            ],
        ],
      );
    });
    await add(ExportPart.homework, () async {
      final days = await both();
      return ExportSection(
        l10n.exportHomework,
        [l10n.exportDate, l10n.exportSubject, l10n.exportDescription],
        [
          for (final d in days..sort((a, b) => a.date.compareTo(b.date)))
            for (final i in d.items)
              if (!i.isTest && i.type != DashboardItemType.reminder)
                [
                  date.format(d.date),
                  i.subject ?? '',
                  [i.title, i.subtitle].nonNulls.join(' – '),
                ],
        ],
      );
    });
    await add(ExportPart.timetable, () async {
      final w = await ref.read(
        calendarWeekProvider(currentSchoolWeek(DateTime.now())).future,
      );
      return ExportSection(
        l10n.exportTimetable,
        [
          l10n.exportDate,
          l10n.exportHours,
          l10n.exportSubject,
          l10n.exportTeachers,
          l10n.exportRooms,
        ],
        [
          for (final d in w.days)
            for (final l in d.lessons)
              [
                date.format(d.date),
                l.fromHour == l.toHour
                    ? '${l.fromHour}.'
                    : '${l.fromHour}.–${l.toHour}.',
                l.subject,
                l.teachers.join(', '),
                l.rooms.join(', '),
              ],
        ],
      );
    });
    await add(ExportPart.messages, () async {
      final m = await ref.read(messagesProvider.future);
      return ExportSection(
        l10n.navMessages,
        [
          l10n.exportDate,
          l10n.exportFrom,
          l10n.exportMessageSubject,
          l10n.exportText,
        ],
        [
          for (final x in m)
            [
              x.sentAt == null ? '' : date.format(x.sentAt!),
              x.from ?? '',
              x.subject,
              x.lines.map((l) => l.runs.map((r) => r.text).join()).join(' '),
            ],
        ],
      );
    });
    return out;
  }

  Future<void> _share(File file, String name) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final saved = await ref.read(fileActionsProvider).saveOrShare(file, name);
    if (saved != null) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportSaved(saved))));
    }
  }

  Future<File> _temp(String name) async {
    final dir = await getTemporaryDirectory();
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  Future<void> _export() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final sections = await _sections(l10n);
      if (sections.length < _parts.length) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.exportPartial)));
      }
      final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final name = 'register-$stamp.${_format.name}';
      final file = await _temp(name);
      if (_format == ExportFormat.csv) {
        await file.writeAsString('﻿${sectionsCsv(sections)}\r\n');
      } else {
        final who = ref.read(sessionProvider)?.config.fullName;
        await file.writeAsBytes(
          await sectionsPdf(
            sections,
            [l10n.exportAllTitle, ?who].join(' – '),
            l10n.exportFooter(
              DateFormat.yMd(l10n.localeName).format(DateTime.now()),
            ),
          ),
        );
      }
      await _share(file, name);
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _calendarFile() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final days = await ref.read(dashboardProvider(true).future);
      final items = [
        for (final d in days)
          for (final i in d.items)
            if (i.type != DashboardItemType.reminder) (date: d.date, item: i),
      ];
      final file = await _temp('dreg-client.ics');
      await file.writeAsString(testsIcs(items, DateTime.now()));
      // Android: the calendar app opens and offers to import.
      if (AppPlatform.isAndroid &&
          await ref.read(fileActionsProvider).open(file)) {
        return;
      }
      await _share(file, 'dreg-client.ics');
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String label(ExportPart p) => switch (p) {
      ExportPart.grades => l10n.navGrades,
      ExportPart.absences => l10n.navAbsences,
      ExportPart.tests => l10n.testsTab,
      ExportPart.homework => l10n.exportHomework,
      ExportPart.timetable => l10n.exportTimetable,
      ExportPart.messages => l10n.navMessages,
    };
    return PageScaffold(
      title: l10n.navExport,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(
                children: [
                  ListTile(
                    title: Text(l10n.exportChoose),
                    subtitle: Text(l10n.exportChooseSubtitle),
                  ),
                  for (final p in ExportPart.values)
                    CheckboxListTile(
                      key: Key('export.${p.name}'),
                      title: Text(label(p)),
                      value: _parts.contains(p),
                      onChanged: (v) => setState(
                        () => v == true ? _parts.add(p) : _parts.remove(p),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        SegmentedButton<ExportFormat>(
                          segments: const [
                            ButtonSegment(
                              value: ExportFormat.pdf,
                              label: Text('PDF'),
                            ),
                            ButtonSegment(
                              value: ExportFormat.csv,
                              label: Text('CSV'),
                            ),
                          ],
                          selected: {_format},
                          onSelectionChanged: (s) =>
                              setState(() => _format = s.first),
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          key: const Key('export.go'),
                          onPressed: _parts.isEmpty || _busy ? null : _export,
                          icon: const Icon(Icons.ios_share),
                          label: Text(l10n.exportTooltip),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          MaxWidth(
            child: Card(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: ListTile(
                key: const Key('export.ics'),
                leading: const Icon(Icons.event_available_outlined),
                title: Text(l10n.exportIcs),
                subtitle: Text(l10n.exportIcsSubtitle),
                onTap: _calendarFile,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
