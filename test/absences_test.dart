import 'package:dreg_client/features/absences/absences_models.dart';
import 'package:dreg_client/features/absences/absences_page.dart';
import 'package:dreg_client/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Locale;

import 'fixture_loader.dart';

void main() {
  test('parses the absences fixture', () async {
    final a = Absences.fromJson(await loadJsonFixture('absences.json'));
    expect(a.groups, hasLength(3));
    // Newest first.
    expect(a.groups.first.firstDay, DateTime(2025, 12, 5));
    expect(a.groups.first.status, AbsenceStatus.notYetJustified);
    expect(a.groups.first.hours.single.cameLate, 10);
    expect(a.groups.first.hours.single.whole, isFalse);
    final sick = a.groups[1];
    expect(sick.status, AbsenceStatus.justified);
    expect(sick.reason, 'Krankheit');
    expect(sick.signature, 'Erziehungsberechtigte/r');
    expect(sick.signedAt, DateTime(2025, 11, 19, 7, 30));
    expect(sick.hours.map((h) => h.hour), [1, 2, 3, 4, 5, 6]);
    expect(a.groups[2].status, AbsenceStatus.forSchool);
    expect(a.groups[2].note, 'Lehrausgang');

    expect(a.future.single.startHour, 5);
    expect(a.future.single.endHour, 6);
    expect(a.stats.total, 8);
    expect(a.stats.percentage, 1.9);
    expect(a.stats.delayed, 1);
    expect(a.canEdit, isTrue);
  });

  test('broken or missing fields never crash', () {
    final a = Absences.fromJson({
      'absences': [
        {'justified': 'x', 'group': 'nope'},
        {
          'group': [
            {'date': '2026-01-10', 'hour': 2},
            {'date': null, 'hour': 3},
          ],
        },
      ],
      'futureAbsences': [
        {'startDate': 'soon'},
      ],
      'statistics': null,
    });
    expect(a.groups, hasLength(1));
    expect(a.groups.single.status, AbsenceStatus.notYetJustified);
    expect(a.groups.single.hours.single.minutes, 50);
    expect(a.future, isEmpty);
    expect(a.stats.total, isNull);
    expect(Absences.fromJson(null).groups, isEmpty);
  });

  test('lesson numbers become ranges', () {
    expect(hourRanges([3, 1, 2, 5]), [(1, 3), (5, 5)]);
    final l10n = lookupAppLocalizations(const Locale('de'));
    expect(hoursText(l10n, [1, 2, 3, 4, 5, 6]), '1.–6. Stunde');
    expect(hoursText(l10n, [2]), '2. Stunde');
    expect(hoursText(l10n, [1, 2, 4]), '1.–2. Stunde, 4. Stunde');
  });
}
