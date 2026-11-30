import 'package:flutter_test/flutter_test.dart';
import 'package:wslrun_app/main.dart';

void main() {
  testWidgets('App renders', (WidgetTester tester) async {
    await tester.pumpWidget(const WslRunApp());
    expect(find.text('오프라인 초대장'), findsWidgets);
  });
}
