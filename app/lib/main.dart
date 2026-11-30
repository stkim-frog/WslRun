import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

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
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
    );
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
      home: const MainShell(),
    );
  }
}

/// 메인 셸 — 하단 탭: [초대장 만들기] / [초대장 리스트]
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: const [CreateInvitationTab(), InvitationListTab()],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            selectedIcon: Icon(Icons.add_circle),
            label: '추가하기',
          ),
          NavigationDestination(icon: Icon(Icons.list_alt), label: '초대장 리스트'),
        ],
      ),
    );
  }
}

/// 초대장 만들기 탭 — 웹 생성 폼과 동일한 항목
class CreateInvitationTab extends StatefulWidget {
  const CreateInvitationTab({super.key});

  @override
  State<CreateInvitationTab> createState() => _CreateInvitationTabState();
}

class _CreateInvitationTabState extends State<CreateInvitationTab> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _title = TextEditingController();
  final _capacity = TextEditingController();
  final _placeName = TextEditingController();
  final _placeAddress = TextEditingController();
  final _placeLat = TextEditingController();
  final _placeLng = TextEditingController();
  final _description = TextEditingController();
  DateTime? _eventAt;
  bool _dateError = false;
  XFile? _image;
  bool _submitting = false;
  String? _message;

  @override
  void dispose() {
    for (final c in [
      _title,
      _capacity,
      _placeName,
      _placeAddress,
      _placeLat,
      _placeLng,
      _description,
    ]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _eventAt ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eventAt ?? now),
    );
    if (time == null) return;
    setState(() {
      _eventAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _dateError = false;
    });
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked != null) setState(() => _image = picked);
  }

  void _scrollToTop() {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      _scrollToTop();
      return;
    }
    if (_eventAt == null) {
      setState(() => _dateError = true);
      _scrollToTop();
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    try {
      final client = Supabase.instance.client;

      String? imageUrl;
      if (_image != null) {
        final bytes = await _image!.readAsBytes();
        // 매직 바이트로 포맷 판별 — 카카오 OG가 content-type을 검사하므로 정확해야 함
        final isPng =
            bytes.length > 8 &&
            bytes[0] == 0x89 &&
            bytes[1] == 0x50 &&
            bytes[2] == 0x4E &&
            bytes[3] == 0x47;
        final ext = isPng ? 'png' : 'jpg';
        final mime = isPng ? 'image/png' : 'image/jpeg';
        final path = 'app-${DateTime.now().millisecondsSinceEpoch}.$ext';
        await client.storage
            .from('place-images')
            .uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: mime, upsert: false),
            );
        imageUrl = client.storage.from('place-images').getPublicUrl(path);
      }

      final result = await client.rpc(
        'create_invitation',
        params: {
          'p_title': _title.text.trim(),
          'p_event_at': _eventAt!.toUtc().toIso8601String(),
          'p_capacity': int.parse(_capacity.text.trim()),
          'p_description': _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
          'p_place_name': _placeName.text.trim().isEmpty
              ? null
              : _placeName.text.trim(),
          'p_place_address': _placeAddress.text.trim().isEmpty
              ? null
              : _placeAddress.text.trim(),
          'p_place_lat': double.tryParse(_placeLat.text.trim()),
          'p_place_lng': double.tryParse(_placeLng.text.trim()),
          'p_place_image_url': imageUrl,
        },
      );

      final ok = result is Map && result['ok'] == true;
      if (!ok) {
        setState(() => _message = '초대장 생성에 실패했습니다.');
        return;
      }
      final slug = result['slug'] as String;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('초대장이 생성되었습니다.')));
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => InvitationScreen(invitationId: slug)),
      );
    } catch (_) {
      setState(() => _message = '초대장 생성에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset('assets/logo.png', width: 44, height: 44),
              ),
              const SizedBox(width: 10),
              Text(
                'SLOWRUN',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                  color: Colors.black87,
                  backgroundColor: const Color(0xFFFEE500),
                ),
              ),
            ],
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: '모임 이름 *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? '필수 항목입니다' : null,
                  ),
                  const SizedBox(height: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickDateTime,
                        icon: Icon(
                          Icons.event,
                          color: _dateError ? Colors.red : null,
                        ),
                        label: Text(
                          _eventAt == null
                              ? '일시 *'
                              : '${_eventAt!.year}-${_eventAt!.month.toString().padLeft(2, '0')}-${_eventAt!.day.toString().padLeft(2, '0')} '
                                    '${_eventAt!.hour.toString().padLeft(2, '0')}:${_eventAt!.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: _dateError ? Colors.red : null,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: _dateError
                              ? const BorderSide(color: Colors.red)
                              : null,
                        ),
                      ),
                      if (_dateError)
                        const Padding(
                          padding: EdgeInsets.only(top: 6, left: 4),
                          child: Text(
                            '필수 항목입니다',
                            style: TextStyle(color: Colors.red, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _capacity,
                    decoration: const InputDecoration(
                      labelText: '정원 *',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return (n == null || n <= 0) ? '1 이상의 숫자를 입력하세요' : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _placeName,
                    decoration: const InputDecoration(
                      labelText: '장소',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _placeAddress,
                    decoration: const InputDecoration(
                      labelText: '주소',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _placeLat,
                          decoration: const InputDecoration(
                            labelText: '위도',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _placeLng,
                          decoration: const InputDecoration(
                            labelText: '경도',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      _image == null ? '장소 사진' : '사진 선택됨: ${_image!.name}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _description,
                    decoration: const InputDecoration(
                      labelText: '안내 메시지',
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 3,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFEE500),
            foregroundColor: Colors.black87,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? '생성 중...' : '초대장 만들기'),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _message!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.red),
            ),
          ),
      ],
    );
  }
}

/// 초대장 리스트 탭 — 코드 입력 + 최근 본 초대장
class InvitationListTab extends StatefulWidget {
  const InvitationListTab({super.key});

  @override
  State<InvitationListTab> createState() => _InvitationListTabState();
}

class _InvitationListTabState extends State<InvitationListTab> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _invitations = [];
  Map<String, int> _attendeeCounts = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadInvitations();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadInvitations() async {
    try {
      final client = Supabase.instance.client;
      final data = await client
          .from('invitation')
          .select('id,slug,title,event_at,place_name,capacity')
          .order('event_at', ascending: true)
          .limit(50);
      final responses = await client.from('response').select('invitation_id');
      final counts = <String, int>{};
      for (final r in responses as List) {
        final id = r['invitation_id'] as String;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      if (mounted) {
        setState(() {
          _invitations = List<Map<String, dynamic>>.from(data as List);
          _attendeeCounts = counts;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatEventAt(String? iso) {
    if (iso == null) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _open(String ref) async {
    if (ref.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => InvitationScreen(invitationId: ref)),
    );
    // 초대장 화면에서 돌아오면 참석자 수 갱신
    _loadInvitations();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadInvitations,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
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
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => _open(_extractRef(_controller.text)),
                    child: const Text('초대장 열기'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('초대장 목록', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_invitations.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('등록된 초대장이 없습니다.')),
            )
          else
            for (final inv in _invitations)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.mail_outline),
                  title: Text(
                    inv['title'] as String? ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      _formatEventAt(inv['event_at'] as String?),
                      inv['place_name'] as String? ?? '',
                      '${_attendeeCounts[inv['id']] ?? 0}/${inv['capacity'] ?? '-'}명',
                    ].where((s) => s.isNotEmpty).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open((inv['slug'] ?? inv['id']) as String),
                ),
              ),
        ],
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
    await prefs.setString('recent_invites', jsonEncode(list.take(10).toList()));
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
      final canonicalRef =
          (inv['slug'] as String?) ?? (inv['id'] as String?) ?? ref;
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
        setState(
          () => _message = reason == 'full' ? '정원이 마감되었습니다.' : '응답 처리에 실패했습니다.',
        );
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
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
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
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              '정원 마감',
                              style: TextStyle(
                                color: Colors.red,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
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
                      Text(
                        '참석 현황: $_attend/$capacity명 (남은 자리 ${capacity - _attend})',
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: capacity > 0 ? _attend / capacity : 0,
                          minHeight: 8,
                          backgroundColor: Colors.grey.shade300,
                          valueColor: const AlwaysStoppedAnimation(
                            Color(0xFFFEE500),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '참석 $_attend · 미정 $_maybe · 불참 $_decline',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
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
                        onPressed: _loading || isFull
                            ? null
                            : () => _respond('attend'),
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
                  child: Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              if (isFull)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    '정원이 마감되었습니다.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
