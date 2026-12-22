import 'package:dreg_client/core/api/json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dates in the formats a server might send', () {
    expect(asDateTime('2026-12-16 14:05:00'), DateTime(2026, 12, 16, 14, 5));
    expect(asDateTime('16.12.2026 14:05'), DateTime(2026, 12, 16, 14, 5));
    expect(asDateTime('16.12.2026'), DateTime(2026, 12, 16));
    expect(asDateTime(1797516300)?.year, 2026); // Unix seconds
    expect(asDateTime('32.13.2026'), isNull);
    expect(asDateTime('morgen'), isNull);
  });

  test('entry time: known field, other spellings, the created text', () {
    expect(
      entryTime({'createdTimeStamp': '2026-12-16 14:05:00'}),
      DateTime(2026, 12, 16, 14, 5),
    );
    expect(
      entryTime({'insertDate': '2026-12-15 08:00:00'}),
      DateTime(2026, 12, 15, 8),
    );
    expect(
      entryTime({'created': 'Maria Rossi, 16.12.2026 14:05'}),
      DateTime(2026, 12, 16, 14, 5),
    );
    // Not when it was cancelled or changed.
    expect(
      entryTime({
        'cancelledTimeStamp': '2026-12-17 09:00:00',
        'updatedTimeStamp': '2026-12-17 09:00:00',
        'created': 'Maria Rossi',
      }),
      isNull,
    );
  });
}
