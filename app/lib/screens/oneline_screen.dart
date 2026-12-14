import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../categories.dart';
import '../image_upload.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'detail_screen.dart';

/// 한줄초대 — 한 줄 설명 → AI가 초안 작성 → 수정 후 바로 생성
/// 웹 /oneline과 동일 플로우: /api/ai-compose → /api/pixabay-suggest → RPC create_invitation_v5
class OnelineScreen extends StatefulWidget {
  const OnelineScreen({super.key});

  @override
  State<OnelineScreen> createState() => _OnelineScreenState();
}

// 한 줄 입력 예시 — 카테고리 15종 커버, 탭하면 입력란에 채워짐 (가로 스크롤 칩)
// AI 생성 이미지 화풍 선택지 — /api/generate-image THEMES 키
const _aiThemes = [
  ('warm', '따뜻한 일러스트'),
  ('minimal', '미니멀 플랫'),
  ('dreamy', '감성 수채화'),
  ('festive', '화려한 축제'),
];
const _examples = [
  '🎄 다음 주 토요일 저녁 크리스마스 이브 가족 모임, 강남 레스토랑 6명',
  '🍻 금요일 저녁 회사 팀 회식, 홍대 포차 12명',
  '🥂 12월 31일 밤 서울숲에서 연말 송년 파티, 친구들 15명',
  '🎂 이번 주 토요일 친구 생일파티, 강남역 카페 8명',
  '🏃 다음 달 첫째 주 토요일 오전 동호회 정기 러닝 모임, 10명',
  '🍱 이번 주말 가족과 한강공원 소풍, 돗자리와 도시락 준비, 4명',
  '⛺ 다음 달 첫째 주 금요일 강원도 오토캠핑 2박 3일, 6명',
  '🥾 이번 주일 오전 북한산 등산, 동호회 회원 8명',
  '🎬 금요일 밤 영화관에서 최신 영화 감상 모임, 강남 CGV 5명',
  '🎲 토요일 오후 홍대 보드게임 카페에서 보드게임 대회, 10명',
  '☕ 이번 주 수요일 오후 성수동 브런치 카페 모임, 4명',
  '⚽ 다음 주 토요일 오전 풋살 모임, 송파구 풋살장 10명',
  '🎨 이번 주말 전시회 관람 후 근처 카페, 미술 동호회 8명',
  '🏖️ 이번 주 토요일 경주 당일치기 여행, 단체 버스 투어 20명',
  '📚 매월 둘째 주 수요일 저녁 독서모임, 강남 독립서점 8명',
  '💍 다음 달 둘째 주 토요일 오후 웨딩홀에서 결혼식, 지인 50명',
  '👶 이번 주 토요일 호텔 연회장에서 아기 돌잔치, 가족 20명',
];

class _OnelineScreenState extends State<OnelineScreen> {
  final _input = TextEditingController();
  bool _loading = false;
  String? _msg;

  // AI 초안 — 사용자가 수정 가능
  final _title = TextEditingController();
  final _capacity = TextEditingController();
  final _placeName = TextEditingController();
  final _placeAddress = TextEditingController();
  final _description = TextEditingController();
  DateTime? _eventAt;
  bool _hasDraft = false;

  // 사진 추천 — {id, thumb, full}
  List<Map<String, dynamic>> _suggestions = const [];
  bool _suggestLoading = false;
  String? _imageUrl; // R2 pub-* URL — 제출 시 p_place_image_url
  bool _uploading = false;
  bool _submitting = false;
  // 모임 종료 후 처리 — keep(유지) | hide(비공개) | delete7/delete30(자동 삭제+유예)
  String _postEvent = 'keep';

  // AI 생성 이미지 — 1장 생성 + 다시 생성 (Pixabay 추천과 별도 섹션)
  String _photoCtx = '';
  String _draftCategory = '';
  String _aiTheme = 'warm';
  String? _aiGenUrl;
  bool _aiGenLoading = false;
  // AI 이미지는 초안 최초 생성 시 1회만 자동 생성
  bool _aiAutoDone = false;

  @override
  void dispose() {
    for (final c in [
      _input,
      _title,
      _capacity,
      _placeName,
      _placeAddress,
      _description,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// AI 초안 생성 — /api/ai-compose(kind=invitation)
  Future<void> _runCompose() async {
    final text = _input.text.trim();
    if (text.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _msg = null;
    });
    try {
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/ai-compose'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'text': text, 'kind': 'invitation'}),
          )
          .timeout(const Duration(seconds: 60));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final v = data['data'] as Map<String, dynamic>?;
      final desc = v?['description'] as String?;
      if (data['ok'] != true || v == null || desc == null) {
        setState(() => _msg = 'AI 작성에 실패했습니다. 다시 시도해주세요.');
        return;
      }
      setState(() {
        _title.text = (v['title'] as String?) ?? '';
        _capacity.text = v['capacity'] == null ? '' : '${v['capacity']}';
        _placeName.text = (v['place_name'] as String?) ?? '';
        _placeAddress.text = (v['place_address'] as String?) ?? '';
        _description.text = desc;
        final ev = v['event_at'] as String?;
        _eventAt = ev == null ? null : DateTime.tryParse(ev);
        _hasDraft = true;
        _msg = '✨ AI가 초안을 작성했습니다 — 내용을 확인·수정 후 만들기를 눌러주세요.';
      });
      final pc = (v['photo_context'] as String?)?.trim();
      final cat = (v['category'] as String?) ?? '';
      setState(() {
        _photoCtx = pc ?? '';
        _draftCategory = cat;
      });
      if (pc != null && pc.isNotEmpty) unawaited(_loadSuggestions(pc));
      // AI 생성 이미지는 최초 1회만 자동 생성 — 이후는 버튼으로 수동 생성
      if (!_aiAutoDone) {
        _aiAutoDone = true;
        unawaited(
          _generateAiImage(
            phrase: (pc != null && pc.isNotEmpty) ? pc : text,
            category: cat,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _msg = '네트워크 오류로 AI 작성에 실패했습니다.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 사진 추천 — /api/pixabay-suggest
  Future<void> _loadSuggestions(String context) async {
    setState(() => _suggestLoading = true);
    try {
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/pixabay-suggest'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'context': context}),
          )
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['photos'] is List) {
        setState(() {
          _suggestions = List<Map<String, dynamic>>.from(
            (data['photos'] as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
        });
      }
    } catch (_) {
      // 추천 실패는 무시 — 사진 없이 진행 가능
    } finally {
      if (mounted) setState(() => _suggestLoading = false);
    }
  }

  /// 추천 사진 선택 — Pixabay URL 다운로드 → R2 pub-* 업로드
  Future<void> _pickPhoto(Map<String, dynamic> photo) async {
    final full = photo['full'] as String? ?? '';
    if (full.isEmpty || _uploading) return;
    setState(() => _uploading = true);
    try {
      final res = await http
          .get(Uri.parse(full))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw StateError('download failed');
      final up = await uploadImageBytes('public', res.bodyBytes, 'image/jpeg');
      if (!mounted) return;
      if (up != null && up.url.isNotEmpty) {
        setState(() => _imageUrl = up.url);
      } else {
        _snack('사진을 가져오지 못했습니다.');
      }
    } catch (_) {
      if (mounted) _snack('사진을 가져오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// AI 생성 이미지 — /api/generate-image. 생성 URL은 이미 R2 공개 URL이라
  /// 재업로드 없이 p_place_image_url로 바로 사용. 다시 생성 시 이전 이미지는 exclude.
  /// 자동 선택하지 않고 섹션 하단에 표시 — 탭해야 선택됨.
  Future<void> _generateAiImage({String? phrase, String? category}) async {
    if (_aiGenLoading) return;
    setState(() => _aiGenLoading = true);
    try {
      final ph =
          phrase ??
          (_photoCtx.isNotEmpty
              ? _photoCtx
              : (_input.text.trim().isNotEmpty
                  ? _input.text.trim()
                  : _title.text.trim()));
      final res = await http
          .post(
            Uri.parse('$siteUrl/api/generate-image'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'theme': _aiTheme,
              'phrase': ph,
              'category': category ?? _draftCategory,
              'imageStyle': 'illustration',
              'fresh': _aiGenUrl != null,
              'exclude': _aiGenUrl != null ? [_aiGenUrl] : <String>[],
            }),
          )
          .timeout(const Duration(seconds: 90));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (!mounted) return;
      final url = data['url'] as String?;
      if (data['ok'] == true && url != null && url.isNotEmpty) {
        setState(() => _aiGenUrl = url);
      } else {
        _snack('AI 이미지 생성에 실패했습니다. 다시 시도해주세요.');
      }
    } catch (_) {
      if (mounted) {
        _snack('네트워크 오류로 AI 이미지 생성에 실패했습니다.');
      }
    } finally {
      if (mounted) setState(() => _aiGenLoading = false);
    }
  }

  /// 생성된 AI 이미지를 초대장 사진으로 선택
  void _selectAiImage() {
    final url = _aiGenUrl;
    if (url == null) return;
    setState(() => _imageUrl = url);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg)));
  }

  // 예시 목록 바텀시트 — 탭하면 입력란에 채워지고 닫힘
  void _showExamples() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final examples = orderedExamples(_examples);
        return SafeArea(
          // 시트가 상태바(시스템 상단 메뉴) 영역까지 올라가지 않도록 높이 제한
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
            ),
            child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '💡 한 줄 예시',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('닫기', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: examples.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final ex = examples[i];
                      return InkWell(
                        onTap: () {
                          setState(() => _input.text = ex);
                          Navigator.pop(ctx);
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: kBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: kLine),
                          ),
                          child: Text(
                            ex,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: kSubText,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _eventAt ?? now.add(const Duration(days: 1)),
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eventAt ?? now),
    );
    if (time == null || !mounted) return;
    setState(() {
      _eventAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  bool get _valid {
    if (!_hasDraft) return false;
    if (_title.text.trim().isEmpty || _eventAt == null) return false;
    final cap = int.tryParse(_capacity.text.trim());
    return cap != null && cap > 0;
  }

  /// 초대장 생성 — create_screen._submit과 동일 경로 (RPC create_invitation_v5)
  Future<void> _submit() async {
    if (_submitting || !_valid) return;
    setState(() => _submitting = true);
    try {
      final client = Supabase.instance.client;
      ResponseKeyPair? respKeyPair;
      try {
        respKeyPair = await generateResponseKeyPair();
      } catch (_) {
        respKeyPair = null;
      }
      // 종료 후 처리 — v6 RPC 우선, 미적용 환경은 v5로 폴백
      final (action, graceDays) = switch (_postEvent) {
        'hide' => ('hide', 7),
        'delete7' => ('delete', 7),
        'delete30' => ('delete', 30),
        _ => ('keep', 7),
      };
      final params = <String, dynamic>{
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
        'p_place_lat': null,
        'p_place_lng': null,
        'p_place_image_url': _imageUrl,
        'p_place_url': null,
        'p_place_image_enc_path': null,
        'p_response_pubkey': respKeyPair?.publicB64,
        'p_bgm': null,
      };
      dynamic result;
      try {
        result = await client.rpc(
          'create_invitation_v6',
          params: {
            ...params,
            'p_post_event_action': action,
            'p_delete_grace_days': graceDays,
          },
        );
      } catch (_) {
        result = await client.rpc('create_invitation_v5', params: params);
      }
      final ok = result is Map && result['ok'] == true;
      if (!ok) {
        setState(() => _msg = '초대장 생성에 실패했습니다.');
        return;
      }
      final slug = result['slug'] as String;
      final invId = result['id'] as String;
      if (respKeyPair != null) {
        await saveResponseKey(invId, respKeyPair);
      }
      await recordRegistryVisit(slug, _title.text.trim(), role: 'made');
      final adminToken = result['admin_token'] as String?;
      if (adminToken != null && adminToken.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('wslrun_admin_app:$slug', adminToken);
      }
      if (!mounted) return;
      _snack('초대장이 생성되었습니다.');
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InvitationDetailScreen(invitationId: slug),
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _msg = '초대장 생성에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kCard,
        foregroundColor: kText,
        elevation: 0,
        title: const Text(
          '✨ 한줄초대',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        // 하단 시스템 내비게이션(제스처 바) 영역만큼 추가 여백 —
        // '이대로 만들기' 버튼이 키와 겹치지 않도록 한다.
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF7C4DFF), Color(0xFF536DFE), Color(0xFF40C4FF)],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '한 줄만 적으면 AI가 초대장을 작성해드립니다',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 한 줄 입력
          TextField(
            controller: _input,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _runCompose(),
            decoration: fieldDecoration(
              null,
              hint: '예: 토요일 저녁 강남에서 동료 회식',
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _loading ? null : _runCompose,
              style: FilledButton.styleFrom(
                backgroundColor: kYellow,
                foregroundColor: kInk,
                minimumSize: const Size(64, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(
                _loading ? '작성 중…' : '✨ AI 작성',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _msg!,
                style: const TextStyle(fontSize: 11, color: kSubText),
              ),
            ),
          const SizedBox(height: 10),
          // 예시 보기 버튼 — 탭하면 바텀시트로 예시 목록 (카테고리 월별 순서 정렬)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _showExamples,
              icon: const Text('💡', style: TextStyle(fontSize: 13)),
              label: Text(
                '예시 ${_examples.length}개 보기',
                style: const TextStyle(fontSize: 12),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: kText,
                side: const BorderSide(color: kLine),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          if (_hasDraft) ...[
            const SizedBox(height: 16),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '📋 AI 초안 — 수정 후 만들기',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _title,
                    decoration: fieldDecoration('모임 이름 *'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _pickDateTime,
                    icon: const Icon(Icons.event_outlined, size: 18),
                    label: Text(
                      _eventAt == null
                          ? '일시 *'
                          : formatEventAt(_eventAt!.toIso8601String()),
                      style: const TextStyle(fontSize: 14),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _capacity,
                    decoration: fieldDecoration('정원 *', hint: '예: 10'),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _placeName,
                    decoration: fieldDecoration('장소'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _placeAddress,
                    decoration: fieldDecoration('주소'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _description,
                    maxLines: 4,
                    decoration: fieldDecoration('안내 메시지'),
                  ),
                  const SizedBox(height: 14),
                  // 사진 추천
                  const Text(
                    '🖼️ 실사사진 (선택)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: kSubText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_suggestLoading && _suggestions.isEmpty)
                    const Text(
                      '사진을 고르는 중…',
                      style: TextStyle(fontSize: 11, color: kSubText),
                    )
                  else if (_suggestions.isNotEmpty)
                    SizedBox(
                      height: 72,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _suggestions.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, i) {
                          final p = _suggestions[i];
                          final thumb = p['thumb'] as String? ?? '';
                          return GestureDetector(
                            onTap: () => _pickPhoto(p),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 72,
                                height: 72,
                                color: kLine,
                                child: thumb.isEmpty
                                    ? const Icon(
                                        Icons.image_outlined,
                                        color: kSubText,
                                      )
                                    : Image.network(
                                        thumb,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            const Icon(
                                          Icons.broken_image_outlined,
                                          color: kSubText,
                                        ),
                                      ),
                              ),
                            ),
                          );
                        },
                      ),
                    )
                  else
                    const Text(
                      '사진 없이 만들 수도 있습니다 — 카톡 공유 시 기본 이미지가 쓰입니다.',
                      style: TextStyle(fontSize: 11, color: kSubText),
                    ),
                  const SizedBox(height: 10),
                  // AI 생성 이미지 — 1장 생성, 마음에 들면 유지/다시 생성
                  const Text(
                    '🎨 AI 생성 이미지',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: kSubText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 30,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _aiThemes.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, i) {
                        final (key, label) = _aiThemes[i];
                        final sel = _aiTheme == key;
                        return GestureDetector(
                          onTap: () => setState(() => _aiTheme = key),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: sel ? const Color(0xFFFDE68A) : kCard,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: sel ? kYellow : kLine,
                              ),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: sel ? kInk : kSubText,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: _aiGenLoading ? null : _generateAiImage,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF8B5CF6),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Text(
                          _aiGenLoading
                              ? '생성 중… (최대 1분)'
                              : _aiGenUrl != null
                                  ? '🔄 다시 생성'
                                  : '✨ AI 이미지 만들기',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      if (_aiGenUrl != null && _imageUrl == _aiGenUrl)
                        const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: Text(
                            '선택됨',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF8B5CF6),
                            ),
                          ),
                        ),
                    ],
                  ),
                  // 생성된 AI 이미지 — 자동 선택되지 않고 하단에 표시, 탭하면 선택
                  if (_aiGenUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: GestureDetector(
                        onTap: _selectAiImage,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _imageUrl == _aiGenUrl
                                  ? const Color(0xFF8B5CF6)
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                          child: Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.network(
                                  _aiGenUrl!,
                                  height: 140,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (_, child, progress) =>
                                      progress == null
                                          ? child
                                          : const SizedBox(
                                              height: 140,
                                              child: Center(
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              ),
                                            ),
                                  errorBuilder: (_, _, _) => Container(
                                    height: 140,
                                    color: kLine,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                      color: kSubText,
                                    ),
                                  ),
                                ),
                              ),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                color: const Color(0xFFF5F3FF),
                                child: Text(
                                  _imageUrl == _aiGenUrl
                                      ? '✓ 선택됨'
                                      : '탭해서 초대장 사진으로 선택',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF8B5CF6),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_imageUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.network(
                              _imageUrl!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox(width: 48, height: 48),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              '사진 선택됨',
                              style: TextStyle(
                                fontSize: 12,
                                color: kSubText,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => _imageUrl = null),
                            child: const Text('삭제',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  // 모임 종료 후 처리 — 유지/비공개/자동 삭제
                  DropdownButtonFormField<String>(
                    initialValue: _postEvent,
                    decoration: fieldDecoration('모임 종료 후'),
                    items: const [
                      DropdownMenuItem(
                        value: 'keep',
                        child: Text('유지 — 그대로 보관'),
                      ),
                      DropdownMenuItem(
                        value: 'hide',
                        child: Text('비공개 — 링크 잠금'),
                      ),
                      DropdownMenuItem(
                        value: 'delete7',
                        child: Text('자동 삭제 — 종료 후 7일 뒤'),
                      ),
                      DropdownMenuItem(
                        value: 'delete30',
                        child: Text('자동 삭제 — 종료 후 30일 뒤'),
                      ),
                    ],
                    onChanged: (v) =>
                        setState(() => _postEvent = v ?? 'keep'),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '모임이 끝난 뒤 초대장을 어떻게 처리할지 선택합니다.',
                    style: TextStyle(fontSize: 11, color: kSubText),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: (_valid && !_submitting && !_uploading)
                        ? _submit
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: kYellow,
                      foregroundColor: kInk,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text(
                      _uploading
                          ? '사진 업로드 중…'
                          : _submitting
                              ? '만드는 중…'
                              : '이대로 만들기',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (!_valid)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '모임 이름·일시·정원(1 이상)을 확인해주세요.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: kSubText),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
