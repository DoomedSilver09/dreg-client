import 'dart:convert';

import 'package:dreg_client/features/calendar/calendar_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_loader.dart';

void main() {
  test('parses the calendar fixture', () async {
    final week = CalendarWeek.fromJson(
      jsonDecode(await loadFixture('calendar_student.json')),
    );
    expect(week.days, hasLength(5));
    expect(week.days.first.date, DateTime(2026, 1, 12));
    expect(week.days.first.date.weekday, DateTime.monday);

    final monday = week.days.first.lessons;
    expect(monday, isNotEmpty);
    // sorted by hour
    for (var i = 1; i < monday.length; i++) {
      expect(monday[i].fromHour, greaterThan(monday[i - 1].fromHour));
    }
    final first = monday.first;
    expect(first.subject, isNotEmpty);
    expect(first.start, 7 * 60 + 50);
    expect(first.teachers, isNotEmpty);

    final all = week.days.expand((d) => d.lessons).toList();
    expect(
      all.any((l) => l.toHour > l.fromHour),
      isTrue,
      reason: 'fixture has double lessons',
    );
    final double = all.firstWhere((l) => l.toHour > l.fromHour);
    expect(double.end, greaterThan(double.start! + 50));
  });

  test('survives malformed input and unexpected nesting', () {
    expect(CalendarWeek.fromJson(null).days, isEmpty);
    final week = CalendarWeek.fromJson({
      'garbage': 1,
      '2026-01-13': {
        // one nesting level less than usual
        '1': {
          '1': {
            'isLesson': 1,
            'lesson': {'hour': 1, 'subject': 'x'},
          },
          '2': {'isLesson': 0},
          '3': {
            'isLesson': 1,
            'lesson': {
              'hour': '3',
              'subject': {'name': 'Physik'},
              'rooms': [
                {'name': 'A1'},
                {},
              ],
              'teachers': [
                {'firstName': 'A', 'lastName': null},
              ],
            },
          },
        },
      },
    });
    expect(week.days, hasLength(1));
    final lessons = week.days.single.lessons;
    expect(lessons, hasLength(2));
    expect(lessons.first.subject, '?');
    expect(lessons.last.subject, 'Physik');
    expect(lessons.last.rooms, ['A1']);
    expect(lessons.last.teachers, ['A']);
  });
}
