import 'package:dreg_client/core/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isNewer compares semantic versions', () {
    expect(UpdateChecker.isNewer('1.2.0', '1.1.9'), isTrue);
    expect(UpdateChecker.isNewer('1.10.0', '1.9.0'), isTrue);
    expect(UpdateChecker.isNewer('1.0.0', '1.0.0'), isFalse);
    expect(UpdateChecker.isNewer('0.9.0', '1.0.0'), isFalse);
  });
}
