import 'package:flutter_test/flutter_test.dart';
import 'package:wslrun_app/main.dart';

void main() {
  testWidgets('App renders', (WidgetTester tester) async {
    await tester.pumpWidget(const WslRunApp());
    expect(find.textContaining('아름다운 초대장을 만들어 보세요'), findsWidgets);
  });
}
