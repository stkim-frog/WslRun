import 'package:flutter/material.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/ai_image_screen.dart';
import 'screens/create_screen.dart';
import 'screens/home_screen.dart';
import 'screens/list_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
    throw StateError('SUPABASE_URL / SUPABASE_ANON_KEY dart-define이 필요합니다.');
  }
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  // 카카오톡 공유 SDK — 네이티브 앱 키 (카카오 콘솔 앱 1672688)
  try {
    await KakaoSdk.init(
      nativeAppKey: const String.fromEnvironment(
        'KAKAO_NATIVE_APP_KEY',
        defaultValue: '41c3720895e745c69a83577661ff5a9c',
      ),
      customScheme: 'kakao41c3720895e745c69a83577661ff5a9c',
    );
  } catch (_) {
    // 카카오 SDK 초기화 실패 시 share_plus 폴백으로 동작
  }
  runApp(const WslRunApp());
}

class WslRunApp extends StatelessWidget {
  const WslRunApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WslRun',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kYellow,
          primary: kYellow,
          onPrimary: kInk,
        ),
      ),
      home: const MainShell(),
    );
  }
}

/// 하단 탭 셸 — 홈 / 추가하기 / 초대장 리스트 (05_App_UX_Design §3)
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;
  int _listTick = 0;
  int _homeTick = 0;
  // AI 탭에서 선택한 이미지 → 만들기 탭으로 1회 전달
  String? _pendingAiImageUrl;

  void _goTab(int i) {
    setState(() {
      _tab = i;
      // 탭 진입 시마다 재조회 — 생성/응답 후 최신 상태 반영
      // (0=홈, 1=만들기, 2=AI, 3=목록)
      if (i == 3) _listTick++;
      if (i == 0) _homeTick++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(refreshTick: _homeTick),
          CreateInvitationScreen(
            externalImageUrl: _pendingAiImageUrl,
            onExternalImageConsumed: () =>
                setState(() => _pendingAiImageUrl = null),
          ),
          AiImageScreen(
            onUse: (url) {
              setState(() => _pendingAiImageUrl = url);
              _goTab(1);
            },
          ),
          InvitationListScreen(refreshTick: _listTick),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        // 높이 축소 — 홈 화면 하단 개인정보 안내 링크가 첫 화면에 보이도록 (REQ-042)
        height: 58,
        selectedIndex: _tab,
        onDestinationSelected: _goTab,
        backgroundColor: kCard,
        indicatorColor: kYellow.withValues(alpha: 0.4),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '홈',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: '만들기',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: '목록',
          ),
        ],
      ),
    );
  }
}
