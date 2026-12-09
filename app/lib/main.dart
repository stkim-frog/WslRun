import 'package:material_ui/material_ui.dart';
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
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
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
      title: 'AI 모임 초대방',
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

/// 홈 단일 화면 셸 — 하단 탭 없이 홈에서 카드로 각 화면 진입 (v95~)
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _homeTick = 0;

  /// 홈 카드 메뉴 — 1: 만들기 / 2: AI / 3: 목록
  /// 각 화면을 뒤로가기 가능한 독립 페이지로 push, 복귀 시 홈 갱신
  void _openMenu(int i) {
    final (screen, title) = switch (i) {
      1 => (const CreateInvitationScreen(), '정성초대장'),
      2 => (const AiImageScreen(), '감성초대장'),
      _ => (InvitationListScreen(refreshTick: 0), '초대장목록'),
    };
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: Text(title)),
              body: screen,
            ),
          ),
        )
        .then((_) => setState(() => _homeTick++));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HomeScreen(refreshTick: _homeTick, onOpenMenu: _openMenu),
    );
  }
}
