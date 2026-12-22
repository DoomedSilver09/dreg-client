import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../l10n/app_localizations.dart';
import '../auth/session.dart';
import '../messages/attachments.dart';
import 'grade_math.dart';
import 'grade_models.dart';

enum ExportFormat { pdf, csv }

String _num(double v, String locale) => NumberFormat('0.##', locale).format(v);

String _cell(String? s) {
  final v = (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  return v.contains(RegExp('[;"\n]')) ? '"${v.replaceAll('"', '""')}"' : v;
}

/// One row per grade, `;`-separated (opens directly in spreadsheet apps
/// set to German or Italian), with a header row.
String gradesCsv(GradesOverview o, AppLocalizations l10n) {
  final date = DateFormat('yyyy-MM-dd');
  final time = DateFormat('yyyy-MM-dd HH:mm');
  final rows = [
    [
      l10n.exportSubject,
      l10n.exportDate,
      l10n.exportType,
      l10n.exportGrade,
      l10n.exportWeight,
      l10n.exportDescription,
      l10n.exportEntered,
      l10n.exportCancelled,
    ],
    for (final s in o.subjects)
      for (final g in s.grades)
        [
          s.name,
          g.date == null ? '' : date.format(g.date!),
          g.type ?? '',
          g.value == null ? g.raw : _num(g.value!, l10n.localeName),
          '${g.weight}',
          [g.name, g.description].nonNulls.join(' – '),
          g.createdAt == null ? '' : time.format(g.createdAt!),
          g.cancelled ? 'x' : '',
        ],
  ];
  return '${rows.map((r) => r.map(_cell).join(';')).join('\r\n')}\r\n';
}

/// A printable overview: averages, then every subject's grades.
Future<Uint8List> gradesPdf(
  GradesOverview o,
  AppLocalizations l10n, {
  required int semester,
  String? student,
  DateTime? now,
}) async {
  final doc = pw.Document(title: l10n.exportTitle(semester));
  final locale = l10n.localeName;
  final date = DateFormat.yMd(locale);
  final averages = {
    for (final s in o.subjects) s.id: weightedAverage(s.grades),
  };
  final overall = overallAverage(averages.values);
  String avg(double? v) => v == null ? '–' : _num(v, locale);
  final header = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${l10n.exportFooter(date.format(now ?? DateTime.now()))}  ${c.pageNumber}/${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      ),
      build: (c) => [
        pw.Text(
          l10n.exportTitle(semester),
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        if (student != null) pw.Text(student),
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: [l10n.exportSubject, l10n.exportCount, l10n.exportAverage],
          headerStyle: header,
          cellAlignments: {
            1: pw.Alignment.centerRight,
            2: pw.Alignment.centerRight,
          },
          data: [
            for (final s in o.subjects)
              [
                s.name,
                '${s.grades.where((g) => !g.cancelled).length}',
                avg(averages[s.id]),
              ],
            [l10n.gradesOverall, '', avg(overall)],
          ],
        ),
        for (final s in o.subjects)
          if (s.grades.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              '${s.name} · ${avg(averages[s.id])}',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              headers: [
                l10n.exportDate,
                l10n.exportGrade,
                l10n.exportWeight,
                l10n.exportDescription,
              ],
              headerStyle: header,
              columnWidths: {
                0: const pw.FixedColumnWidth(70),
                1: const pw.FixedColumnWidth(45),
                2: const pw.FixedColumnWidth(55),
              },
              data: [
                for (final g in s.grades)
                  [
                    g.date == null ? '' : date.format(g.date!),
                    (g.value == null ? g.raw : _num(g.value!, locale)) +
                        (g.cancelled ? ' ✕' : ''),
                    '${g.weight} %',
                    [g.type, g.name, g.description].nonNulls.join(' · '),
                  ],
              ],
            ),
          ],
      ],
    ),
  );
  return doc.save();
}

/// Writes the export to a temporary file and shares it (Android) or saves
/// it to Downloads (desktop).
Future<void> exportGrades(
  BuildContext context,
  WidgetRef ref,
  GradesOverview o, {
  required int semester,
  required ExportFormat format,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final session = ref.read(sessionProvider);
  try {
    final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final name = 'noten-$semester-$stamp.${format.name}';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    switch (format) {
      case ExportFormat.csv:
        // BOM: spreadsheet apps then read umlauts correctly.
        await file.writeAsString('﻿${gradesCsv(o, l10n)}');
      case ExportFormat.pdf:
        await file.writeAsBytes(
          await gradesPdf(
            o,
            l10n,
            semester: semester,
            student: session?.config.fullName,
          ),
        );
    }
    final saved = await ref.read(fileActionsProvider).saveOrShare(file, name);
    if (saved != null) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportSaved(saved))));
    }
  } on Object {
    messenger.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
  }
}
