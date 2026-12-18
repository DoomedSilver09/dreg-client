import 'package:dreg_client/core/api/json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('readers return null instead of throwing on wrong types', () {
    expect(asMap([1]), isNull);
    expect(asList({'a': 1}), isEmpty);
    expect(
      mapsIn([
        1,
        'x',
        {'a': 1},
        null,
      ]).toList(),
      [
        {'a': 1},
      ],
    );
    expect(asString(['x']), isNull);
    expect(asText('   '), isNull);
    expect(asInt('12'), 12);
    expect(asInt('7.75'), 7);
    expect(asInt('x'), isNull);
    expect(asDouble('7,25'), 7.25);
    expect(asDouble(null), isNull);
  });

  test('booleans in all the shapes the server uses', () {
    expect(asBool(1), isTrue);
    expect(asBool('1'), isTrue);
    expect(asBool('true'), isTrue);
    expect(asBool(0), isFalse);
    expect(asBool(''), isFalse);
    expect(asBool('maybe'), isNull);
  });

  test('dates', () {
    expect(asDate('2026-12-18'), DateTime(2026, 12, 18));
    expect(asDate('2026-12-18 10:00:00'), DateTime(2026, 12, 18));
    expect(asDate('18.12.2026'), isNull);
    expect(asDateTime('2026-12-18 10:05:00'), DateTime(2026, 12, 18, 10, 5));
    expect(asDateTime(''), isNull);
  });
}
