import 'package:dreg_client/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app starts', (tester) async {
    await tester.pumpWidget(const DregApp());
    expect(find.text('Digitales Register'), findsOneWidget);
  });
}
