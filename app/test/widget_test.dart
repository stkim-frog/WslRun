import 'package:flutter_test/flutter_test.dart';
import 'package:wslrun_app/main.dart';

void main() {
  testWidgets('App renders', (WidgetTester tester) async {
    await tester.pumpWidget(const WslRunApp());
    expect(find.text('안심 모바일 초대장'), findsWidgets);
  });
}
