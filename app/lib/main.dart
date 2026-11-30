import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase 설정값 — `flutter run --dart-define` 로 주입
/// 예: flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

/// 공유 링크 base URL — 웹 초대장 페이지 (`/i/<id>`)
const siteUrl = String.fromEnvironment(
  'SITE_URL',
  defaultValue: 'https://wslrun.duckdns.org',
);

final _uuidRe = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

/// 입력값에서 초대장 코드/UUID 추출 (전체 URL 붙여넣기 지원)
String _extractRef(String input) {
  var s = input.trim();
  final uri = Uri.tryParse(s);
  if (uri != null && uri.pathSegments.isNotEmpty) {
    s = uri.pathSegments.last;
  }
  return s;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  }
  runApp(const WslRunApp());
}

class WslRunApp extends StatelessWidget {
  const WslRunApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '오프라인 초대장',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFEE500)),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

/// 홈 화면 — 초대장 코드 입력 + 최근 본 초대장
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _controller = TextEditingController();
  List<Map<String, String>> _recent = [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recent_invites');
    if (raw == null) return;
    try {
      final list = (jsonDecode(raw) as List)
          .map((e) => Map<String, String>.from(e as Map))
          .toList();
      if (mounted) setState(() => _recent = list);
    } catch (_) {}
  }

  Future<void> _open(String ref) async {
    if (ref.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvitationScreen(invitationId: ref),
      ),
    );
    // 초대장 화면에서 돌아오면 최근 목록 갱신
    _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('오프라인 초대장')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          children: [
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              decoration: const InputDecoration(
                labelText: '초대장 코드 또는 링크',
                hintText: '예: 양송이버섯-049 또는 공유 링크 붙여넣기',
                border: OutlineInputBorder(),
              ),
              onSubmitted: _open,
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFEE500),
                foregroundColor: Colors.black87,
              ),
              onPressed: () => _open(_extractRef(_controller.text)),
              child: const Text('초대장 열기'),
            ),
            if (_recent.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('최근 본 초대장',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final item in _recent)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.mail_outline),
                    title: Text(item['title'] ?? item['ref'] ?? ''),
                    subtitle: Text(item['ref'] ?? ''),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(item['ref'] ?? ''),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 초대장 조회 성공 시 최근 목록에 저장 (ref+제목, 최신순 10개)
Future<void> recordRecentInvitation(String ref, String title) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recent_invites');
    final list = raw == null
        ? <Map<String, String>>[]
        : (jsonDecode(raw) as List)
            .map((e) => Map<String, String>.from(e as Map))
            .toList();
    list.removeWhere((e) => e['ref'] == ref);
    list.insert(0, {'ref': ref, 'title': title});
    await prefs.setString(
        'recent_invites', jsonEncode(list.take(10).toList()));
  } catch (_) {}
}

class InvitationScreen extends StatefulWidget {
  const InvitationScreen({super.key, this.invitationId});

  /// 공유 링크의 초대장 ID. 비어 있으면 입력받음.
  final String? invitationId;

  @override
  State<InvitationScreen> createState() => _InvitationScreenState();
}

class _InvitationScreenState extends State<InvitationScreen> {
  final _idController = TextEditingController();
  final _nameController = TextEditingController();
  Map<String, dynamic>? _invitation;
  int _attend = 0;
  int _decline = 0;
  int _maybe = 0;
  bool _loading = false;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.invitationId != null) {
      _idController.text = widget.invitationId!;
      _load();
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = Supabase.instance.client;
      final ref = _extractRef(_idController.text);
      // UUID 형식이면 id로, 아니면 slug(채소명-숫자)로 조회
      var query = client.from('invitation').select();
      query = _uuidRe.hasMatch(ref)
          ? query.eq('id', ref)
          : query.eq('slug', ref);
      final inv = await query.single();
      final responses = await client
          .from('response')
          .select('status')
          .eq('invitation_id', inv['id']);

      var attend = 0, decline = 0, maybe = 0;
      for (final r in responses as List) {
        switch (r['status']) {
          case 'attend':
            attend++;
            break;
          case 'decline':
            decline++;
            break;
          case 'maybe':
            maybe++;
            break;
        }
      }

      setState(() {
        _invitation = inv;
        _attend = attend;
        _decline = decline;
        _maybe = maybe;
      });
      final canonicalRef = (inv['slug'] as String?) ??
          (inv['id'] as String?) ??
          ref;
      recordRecentInvitation(canonicalRef, (inv['title'] as String?) ?? '');
    } catch (e) {
      setState(() => _error = '초대장을 불러오지 못했습니다.');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _respond(String status) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _message = '이름을 입력해주세요.');
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final result = await Supabase.instance.client.rpc(
        'respond_to_invitation',
        params: {
          'p_invitation': _invitation!['id'],
          'p_name': name,
          'p_status': status,
        },
      );
      final ok = result is Map && result['ok'] == true;
      if (ok) {
        setState(() => _message = '응답이 기록되었습니다.');
        await _load();
      } else {
        final reason = result is Map ? result['reason'] : null;
        setState(() => _message =
            reason == 'full' ? '정원이 마감되었습니다.' : '응답 처리에 실패했습니다.');
      }
    } catch (_) {
      setState(() => _message = '응답 처리에 실패했습니다.');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _share() async {
    final inv = _invitation;
    if (inv == null) return;
    final title = (inv['title'] as String?) ?? '오프라인 초대장';
    await SharePlus.instance.share(
      ShareParams(
        text: '$title\n$siteUrl/i/${inv["slug"] ?? inv["id"]}',
        subject: title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inv = _invitation;
    final capacity = inv?['capacity'] as int? ?? 0;
    final isFull = _attend >= capacity && capacity > 0;

    return Scaffold(
      appBar: AppBar(title: const Text('오프라인 초대장')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          children: [
            if (inv == null) ...[
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _idController,
                  decoration: const InputDecoration(
                    labelText: '초대장 코드 또는 링크',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FilledButton(
                  onPressed: _loading ? null : _load,
                  child: const Text('불러오기'),
                ),
              ),
            ] else ...[
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            inv['title'] ?? '',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        if (isFull)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text('정원 마감',
                                style: TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('일시: ${inv['event_at'] ?? ''}'),
                    if (inv['place_name'] != null)
                      Text('장소: ${inv['place_name']}'),
                    if (inv['place_address'] != null)
                      Text('주소: ${inv['place_address']}'),
                    if (inv['description'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(inv['description']),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('참석 현황: $_attend/$capacity명 (남은 자리 ${capacity - _attend})'),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: capacity > 0 ? _attend / capacity : 0,
                          minHeight: 8,
                          backgroundColor: Colors.grey.shade300,
                          valueColor:
                              const AlwaysStoppedAnimation(Color(0xFFFEE500)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('참석 $_attend · 미정 $_maybe · 불참 $_decline',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: '이름',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFEE500),
                          foregroundColor: Colors.black87,
                        ),
                        onPressed: _loading || isFull ? null : () => _respond('attend'),
                        child: const Text('참석'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _loading ? null : () => _respond('maybe'),
                        child: const Text('미정'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _loading ? null : () => _respond('decline'),
                        child: const Text('불참'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _share,
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('초대장 공유하기'),
                ),
              ),
              if (_message != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_message!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium),
                ),
              if (isFull)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('정원이 마감되었습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.red)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
