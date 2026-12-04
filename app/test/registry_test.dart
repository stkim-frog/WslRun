import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wslrun_app/util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recordRegistryVisit made → getRegistry 조회', () async {
    SharedPreferences.setMockInitialValues({});
    await recordRegistryVisit('고춧가루-051', '테스트모임', role: 'made');
    final list = await getRegistry();
    expect(list.length, 1);
    expect(list.first.ref, '고춧가루-051');
    expect(list.first.role, 'made');
    // 다시 기록해도 유지
    await recordRegistryVisit('고춧가루-051', '테스트모임', role: 'received');
    final list2 = await getRegistry();
    expect(list2.length, 1);
    expect(list2.first.role, 'made');
  });
}
