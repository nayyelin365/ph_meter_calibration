import 'package:flutter_test/flutter_test.dart';
import 'package:ph_meter_calibrate/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const PhMeterApp());
  });
}
