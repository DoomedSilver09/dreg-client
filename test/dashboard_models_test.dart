import 'dart:convert';

import 'package:dreg_client/features/dashboard/dashboard_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

void main() {
  test('parses the dashboard fixture', () async {
    final days = DashboardDay.listFromJson(
      jsonDecode(await loadFixture('dashboard.json')),
    );
    expect(days, isNotEmpty);
    final items = days.expand((d) => d.items).toList();

    final test = items.firstWhere((i) => i.id == 1001);
    expect(test.type, DashboardItemType.gradeGroup);
    expect(test.isTest, isTrue);
    expect(test.warning, isTrue);
    expect(test.subject, 'Mathematik');

    final reminder = items.firstWhere((i) => i.id == 4001);
    expect(reminder.type, DashboardItemType.reminder);
    expect(reminder.deletable, isTrue);
    expect(reminder.type.wireName, 'homework');

    final grade = items.firstWhere((i) => i.type == DashboardItemType.grade);
    expect(grade.grade, '8.50');
    expect(grade.deletable, isFalse);
  });

  test('survives malformed input', () {
    expect(DashboardDay.listFromJson(null), isEmpty);
    expect(DashboardDay.listFromJson({'date': '2026-01-01'}), isEmpty);
    final days = DashboardDay.listFromJson([
      {'date': 'not a date', 'items': []},
      {
        'date': '2026-01-12',
        'items': [
          {'title': 'no id'},
          {'id': '7', 'type': 'somethingNew', 'checked': '1'},
          'junk',
        ],
      },
    ]);
    expect(days, hasLength(1));
    expect(days.single.items, hasLength(1));
    final item = days.single.items.single;
    expect(item.id, 7);
    expect(item.type, DashboardItemType.unknown);
    expect(item.checked, isTrue);
    expect(item.title, '');
  });
}
