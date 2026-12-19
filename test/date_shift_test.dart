import 'package:dreg_client/core/api/date_shift.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shifts dates in values and keys, keeps times and other data', () {
    final input = {
      '2026-01-12': {
        'deadline': '2026-01-13 07:50:00',
        'text': 'no date here',
        'n': 3,
        'list': ['2025-12-31', null, true],
      },
    };
    expect(shiftDates(input, 7), {
      '2026-01-19': {
        'deadline': '2026-01-20 07:50:00',
        'text': 'no date here',
        'n': 3,
        'list': ['2026-01-07', null, true],
      },
    });
  });

  test('zero offset returns the input unchanged', () {
    final input = {'a': '2026-01-12'};
    expect(identical(shiftDates(input, 0), input), isTrue);
  });

  test('handles month and year boundaries and DST-free arithmetic', () {
    expect(shiftDates('2026-03-28', 2), '2026-03-30');
    expect(shiftDates('2026-12-28', 7), '2027-01-04');
    expect(shiftDates('2026-01-12', -14), '2025-12-29');
  });

  test('the school week to show: next week on weekends', () {
    final thisWeek = DateTime.utc(2026, 12, 14);
    final nextWeek = DateTime.utc(2026, 12, 21);
    expect(currentSchoolWeek(DateTime(2026, 12, 14, 7)), thisWeek); // Mon
    expect(currentSchoolWeek(DateTime(2026, 12, 18, 23, 59)), thisWeek); // Fri
    expect(currentSchoolWeek(DateTime(2026, 12, 19, 0, 1)), nextWeek); // Sat
    expect(currentSchoolWeek(DateTime(2026, 12, 20, 23, 59)), nextWeek); // Sun
    // Friday night before the switch to summer time stays this week.
    expect(
      currentSchoolWeek(DateTime(2027, 3, 26, 23, 30)),
      DateTime.utc(2027, 3, 22),
    );
  });

  test('mondayOf', () {
    expect(mondayOf(DateTime(2026, 12, 18, 15)), DateTime.utc(2026, 12, 14));
    expect(mondayOf(DateTime(2026, 12, 14)), DateTime.utc(2026, 12, 14));
    expect(
      mondayOf(DateTime(2026, 12, 20, 23, 59)),
      DateTime.utc(2026, 12, 14),
    );
    expect(isoDate(DateTime.utc(2026, 1, 5)), '2026-01-05');
  });
}
