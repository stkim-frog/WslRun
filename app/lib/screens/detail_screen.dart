import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bgm.dart';
import '../e2ee.dart';
import '../image_crypto.dart';
import '../image_upload.dart';
import '../resp_crypto.dart';
import '../theme.dart';
import '../util.dart';
import 'admin_screen.dart';

/// 초대장 상세/응답 화면 (05_App_UX_Design §3.3)
class InvitationDetailScreen extends StatefulWidget {
  const InvitationDetailScreen({super.key, required this.invitationId});

  final String invitationId;

  @override
  State<InvitationDetailScreen> createState() => _InvitationDetailScreenState();
}

class _InvitationDetailScreenState extends State<InvitationDetailScreen> {
  final _nameController = TextEditingController();
  final _msgController = TextEditingController();
  Map<String, dynamic>? _inv;
  List<dynamic> _responses = [];
  final Map<String, int> _repeatCounts = {};
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String? _responseMessage;
  String _response = '';
  int _attendeeCount = 0;
  Uint8List? _decryptedImage;
  // E2EE 응답 복호화 결과 — index → {a: 별명, s: status} (개인키 있는 기기만)
  final Map<int, Map<String, String>> _decryptedResp = {};
  // 이 기기에서 만든 초대장인지 — 인사말 복사 카드는 만든 사람에게만 표시
  bool _isMaker = false;
  final _shareMsg = TextEditingController();
  // 인사말 AI 추천 — 키워드 입력 + 생성 문구 칩 (만든 사람 카드 전용)
  final _shareKeyword = TextEditingController();
  Timer? _shareDebounce;
  List<String> _shareGreetings = [];
  bool _shareGreetingsLoading = false;
  String _shareGreetingFor = '';
  // 마지막으로 AI가 삽입한 문구 — 다른 추천 선택 시 교체용
  String? _lastShareGreeting;
  // 프로그램이 마지막으로 설정한 인사말 — 사용자 수정 여부 판별 (자동 입력용)
  String _shareMsgAuto = '';
  // 배경음악 재생 — 초대장에 bgm 트랙이 설정된 경우만 사용
  final AudioPlayer _bgmPlayer = AudioPlayer();
  bool _bgmPlaying = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _msgController.dispose();
    _shareMsg.dispose();
    _shareKeyword.dispose();
    _shareDebounce?.cancel();
    _bgmPlayer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = Supabase.instance.client;
      final ref = widget.invitationId;
      // admin_token은 anon SELECT 권한이 없음 — 필수 컬럼만 명시 조회 (select * 금지)
      // locked 컬럼은 폐쇄형 마이그레이션 이후 존재 — 미적용 환경은 재조회로 폴백
      var columns =
          'id,slug,title,description,event_at,place_name,place_address,'
          'place_lat,place_lng,place_image_url,place_image_enc_path,response_pubkey,place_url,'
          'capacity,share_count,rec_count,locked,bgm,created_at';
      var query = uuidRe.hasMatch(ref)
          ? client.from('invitation').select(columns).eq('id', ref)
          : client.from('invitation').select(columns).eq('slug', ref);
      var data = await query.maybeSingle();
      if (data == null && (columns.contains('locked') || columns.contains('bgm'))) {
        columns = columns
            .replaceAll(',locked', '')
            .replaceAll(',bgm', '');
        query = uuidRe.hasMatch(ref)
            ? client.from('invitation').select(columns).eq('id', ref)
            : client.from('invitation').select(columns).eq('slug', ref);
        data = await query.maybeSingle();
      }
      if (data == null) {
        setState(() {
          _error = '초대장을 찾을 수 없습니다.';
          _loading = false;
        });
        return;
      }
      final responses = await client
          .from('response')
          .select('guest_name,status,ciphertext,rsvp_status,created_at')
          .eq('invitation_id', data['id']);
      // 정원 집계 — E2EE 응답은 rsvp_status, 레거시 평문 응답은 status
      final att = (responses as List)
          .where((r) => (r['rsvp_status'] ?? r['status']) == 'attend')
          .length;

      // E2EE 응답 복호화 — 이 기기에 개인키가 있을 때만 (생성자 기기)
      final decryptedResp = <int, Map<String, String>>{};
      final respPub = data['response_pubkey'] as String?;
      if (respPub != null && respPub.isNotEmpty) {
        final priv = await loadResponseKey(data['id'] as String);
        if (priv != null) {
          for (var i = 0; i < responses.length; i++) {
            final ct = responses[i]['ciphertext'] as String?;
            if (ct == null) continue;
            final d = await decryptResponse(priv, ct);
            if (d != null) decryptedResp[i] = d;
          }
        }
      }

      // 재참여 멤버 — 이 초대장 응답자 중 다른 모임에도 참석한 사람
      final names = (responses as List)
          .map((r) => r['guest_name'] as String?)
          .whereType<String>()
          .where((n) => n.trim().isNotEmpty)
          .toSet()
          .toList();
      final repeat = <String, int>{};
      if (names.isNotEmpty) {
        final allMine = await client
            .from('response')
            .select('guest_name,invitation_id')
            .eq('status', 'attend')
            .inFilter('guest_name', names);
        final seen = <String, Set<String>>{};
        for (final r in allMine as List) {
          final name = r['guest_name'] as String;
          (seen[name] ??= {}).add(r['invitation_id'] as String);
        }
        for (final e in seen.entries) {
          if (e.value.length > 1) repeat[e.key] = e.value.length;
        }
      }

      // 만든 사람 여부 — 레지스트리 role='made'인 기기에서만 인사말 복사 표시
      final regEntries = await getRegistry();
      final isMaker = regEntries.any(
        (e) => e.ref == ref && e.role == 'made',
      );

      final shareMsg = buildShareMessage(
        Map<String, dynamic>.from(data as Map),
        ref,
      );
      setState(() {
        _inv = Map<String, dynamic>.from(data as Map);
        _isMaker = isMaker;
        _shareMsg.text = shareMsg;
        _shareMsgAuto = shareMsg;
        _responses = responses;
        _repeatCounts
          ..clear()
          ..addAll(repeat);
        _decryptedResp
          ..clear()
          ..addAll(decryptedResp);
        _attendeeCount = att;
        _loading = false;
      });
      unawaited(
        recordRegistryVisit(
          ref,
          data['title'] as String? ?? '',
          role: 'received',
        ),
      );
      // 만든 사람 — 인사말 AI 추천 기본 문구 생성
      if (isMaker) unawaited(_loadShareGreetings());
      unawaited(_loadDecryptedImage(data));
    } catch (_) {
      setState(() {
        _error = '초대장을 불러오지 못했습니다.';
        _loading = false;
      });
    }
  }

  /// E2EE 장소 사진 — 이 기기에 키가 있으면 암호문을 복호화해 원본 표시.
  /// 키가 없으면(링크 수신자가 앱으로 직접 진입 등) 공개 미리보기가 표시됨.
  Future<void> _loadDecryptedImage(Map<String, dynamic> inv) async {
    final encPath = inv['place_image_enc_path'] as String?;
    if (encPath == null || encPath.isEmpty) return;
    final key = await loadImageKey(inv['id'] as String);
    if (key == null) return;
    try {
      final encBytes = await downloadEncImage(encPath);
      if (encBytes == null) return;
      final plain = await decryptPlaceImage(encBytes, key);
      if (plain != null && mounted) {
        setState(() => _decryptedImage = plain);
      }
    } catch (_) {
      // 복호화/다운로드 실패 — 미리보기로 폴백
    }
  }

  Future<void> _submitResponse(String response) async {
    if (_inv == null || _submitting) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _responseMessage = '별명을 입력하세요.');
      return;
    }
    setState(() {
      _submitting = true;
      _responseMessage = null;
    });
    try {
      final client = Supabase.instance.client;
      final respPub = _inv!['response_pubkey'] as String?;
      Map? result;
      if (respPub != null && respPub.isNotEmpty) {
        // E2EE 응답 — {별명,status,메시지}를 초대자 공개키로 암호화, 공개 플래그만 평문
        final msg = _msgController.text.trim();
        final ciphertext = await encryptResponse(respPub, {
          'a': name,
          's': response,
          if (msg.isNotEmpty) 'm': msg.length > 200 ? msg.substring(0, 200) : msg,
        });
        result = await client.rpc(
          'respond_to_invitation_v3',
          params: {
            'p_invitation': _inv!['id'],
            'p_ciphertext': ciphertext,
            'p_rsvp_status': response,
            'p_respondent_key': await getOrCreateRespondentKey(
              _inv!['id'] as String,
            ),
            'p_invited_via': 'app',
          },
        );
      } else {
        // 레거시 초대장(공개키 미등록) — 평문 응답 폴백
        result = await client.rpc(
          'respond_to_invitation_v2',
          params: {
            'p_invitation': _inv!['id'],
            'p_name': name,
            'p_status': response,
            'p_invited_via': 'app',
          },
        );
      }
      if (result is Map && result['ok'] == true) {
        setState(() {
          _responseMessage = '응답이 등록되었습니다.';
          _nameController.clear();
          _msgController.clear();
          _response = '';
        });
        _load();
      } else {
        setState(() => _responseMessage = '응답 등록에 실패했습니다. (정원 초과 가능성)');
      }
    } catch (_) {
      setState(() => _responseMessage = '응답 등록에 실패했습니다.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// 응답 표시용 {a: 별명, s: status} — E2EE는 복호화 결과, 레거시는 평문.
  /// 복호화 불가한 암호문 행은 null (비공개 원칙 — 목록 미노출).
  Map<String, String>? _displayResponse(int i) {
    final d = _decryptedResp[i];
    if (d != null) return d;
    final r = _responses[i] as Map;
    final name = r['guest_name'] as String?;
    if (name == null || name.trim().isEmpty) return null;
    return {'a': name, 's': (r['status'] ?? 'maybe') as String};
  }

  /// 우상단 "..." → 관리자 화면 (수정/삭제). 저장/삭제 후 돌아오면 목록 갱신
  Future<void> _openAdmin() async {
    final inv = _inv;
    if (inv == null) return;
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvitationAdminScreen(
          invitationRef: (inv['slug'] ?? inv['id']) as String,
          invitation: inv,
        ),
      ),
    );
    if (!mounted) return;
    if (result == 'deleted') {
      Navigator.of(context).maybePop();
    } else if (result == true) {
      _load();
    }
  }

  /// Private(E2EE) 이미지 공유용 워터마크 원본 — 복호화 결과를 공개 버킷에
  /// 임시 업로드해 카카오 imageUrl로 사용. 복호화 실패/키 없음 시 null.
  Future<String?> _uploadWatermarkedShareImage(Map<String, dynamic> inv) async {
    var plain = _decryptedImage;
    if (plain == null) {
      final encPath = inv['place_image_enc_path'] as String?;
      final key = await loadImageKey(inv['id'] as String);
      if (encPath == null || encPath.isEmpty || key == null) return null;
      try {
        final encBytes = await downloadEncImage(encPath);
        if (encBytes == null) return null;
        plain = await decryptPlaceImage(encBytes, key);
        if (plain != null) _decryptedImage = plain;
      } catch (_) {
        return null;
      }
    }
    if (plain == null) return null;
    try {
      final up = await uploadImageBytes('share', plain, 'image/jpeg');
      return (up != null && up.url.isNotEmpty) ? up.url : null;
    } catch (_) {
      return null;
    }
  }

  /// Private(E2EE) 이미지가 있으면 카톡 공유 이미지 2택을 묻는다 (REQ-035).
  /// ① 픽셀화+워터마크 미리보기 / ② 워터마크 원본(복호화 후 임시 공개 업로드).
  /// 취소 시 공유를 중단하고 상세 화면으로 복귀. Public 이미지는 place_image_url 그대로.
  /// 반환: image=공유할 이미지 URI(없으면 null), cancelled=사용자가 취소했는지
  Future<({Uri? image, bool cancelled})> _kakaoImageUri(
    Map<String, dynamic> inv,
  ) async {
    final encPath = inv['place_image_enc_path'] as String?;
    final isPrivate = encPath != null && encPath.isNotEmpty;
    if (!isPrivate) {
      final u = inv['place_image_url'] as String?;
      return (image: u != null ? Uri.tryParse(u) : null, cancelled: false);
    }
    if (!mounted) return (image: null, cancelled: true);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          '비공개 사진 공유 이미지',
          style: TextStyle(color: kInk),
        ),
        content: const Text(
          '카톡에 보낼 사진을 선택해주세요.\n\n'
          '① 픽셀화+워터마크 미리보기 — 안전하지만 흐릿합니다\n'
          '② 워터마크 이미지 — 선명하지만 사진 원본에 가깝습니다',
          style: TextStyle(color: kInk),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: TextButton.styleFrom(foregroundColor: kInk),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('preview'),
            style: TextButton.styleFrom(foregroundColor: kInk),
            child: const Text('픽셀화 + 워터마크'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('watermark'),
            child: const Text('② 워터마크'),
          ),
        ],
      ),
    );
    if (choice == 'preview') {
      final u = inv['place_image_url'] as String?;
      return (image: u != null ? Uri.tryParse(u) : null, cancelled: false);
    }
    if (choice == 'watermark') {
      final url = await _uploadWatermarkedShareImage(inv);
      return (
        image: url != null ? Uri.tryParse(url) : null,
        cancelled: false,
      );
    }
    return (image: null, cancelled: true);
  }

  /// 히어로 이미지 표시 여부 — Public이거나 복호화 성공 시에만 실제 이미지
  bool get _showHeroImage =>
      _decryptedImage != null ||
      (_inv?['place_image_url'] != null &&
          ((_inv?['place_image_enc_path'] as String?)?.isEmpty ?? true));

  /// Private 이미지 + 키 없음 → 비공개 플레이스홀더 표시
  bool get _showPrivatePlaceholder =>
      _decryptedImage == null &&
      (_inv?['place_image_enc_path'] as String?)?.isNotEmpty == true;

  /// 인사말 키워드 입력 — 0.6초 디바운스 후 AI 추천 재생성
  void _onShareKeywordChanged(String _) {
    _shareDebounce?.cancel();
    _shareDebounce =
        Timer(const Duration(milliseconds: 600), _loadShareGreetings);
  }

  /// 인사말 AI 추천 — /api/generate-greeting (초대장 제목을 모임 종류로 사용)
  /// 인사말이 기본 템플릿/이전 AI값 그대로일 때만 첫 문구를 자동 삽입
  Future<void> _loadShareGreetings() async {
    final title = (_inv?['title'] as String?)?.trim() ?? '';
    final category = title.isEmpty ? '모임' : title;
    final phrase = _shareKeyword.text.trim();
    final key = '$category|$phrase';
    if (_shareGreetingFor == key && _shareGreetings.isNotEmpty) return;
    _shareGreetingFor = key;
    setState(() => _shareGreetingsLoading = true);
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-greeting'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({'category': category, 'style': '', 'phrase': phrase}),
      );
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['greetings'] is List) {
        final list = (data['greetings'] as List).whereType<String>().toList();
        if (list.isNotEmpty) {
          setState(() => _shareGreetings = list);
          if (_shareMsg.text == _shareMsgAuto) {
            _applyShareGreeting(list.first);
          }
        }
      }
    } catch (_) {
      // 실패 시 추천 문구 없음
    } finally {
      if (mounted) setState(() => _shareGreetingsLoading = false);
    }
  }

  /// 추천 문구를 인사말에 삽입 — '참석 여부' 안내 앞에 배치, 없으면 끝에 추가
  /// 이전에 AI가 넣은 문구는 먼저 제거해 중복 삽입 방지
  void _applyShareGreeting(String phrase) {
    var text = _shareMsg.text;
    final prev = _lastShareGreeting;
    if (prev != null && prev.isNotEmpty) {
      text = text.replaceAll(prev, '');
      text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    }
    const marker = '참석 여부를 알려주세요';
    final idx = text.indexOf(marker);
    if (idx >= 0) {
      text = '${text.substring(0, idx)}$phrase\n\n${text.substring(idx)}';
    } else {
      text = text.trim().isEmpty ? phrase : '${text.trim()}\n\n$phrase';
    }
    _shareMsg.text = text;
    _lastShareGreeting = phrase;
    _shareMsgAuto = text;
  }

  /// 배경음악 재생/정지 — 사용자가 탭해야 시작 (모바일 자동재생 정책)
  Future<void> _toggleBgm() async {
    final url = bgmUrl(_inv?['bgm'] as String?);
    if (url == null) return;
    try {
      if (_bgmPlaying) {
        await _bgmPlayer.pause();
        setState(() => _bgmPlaying = false);
      } else {
        await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
        await _bgmPlayer.play(UrlSource(url));
        setState(() => _bgmPlaying = true);
      }
    } catch (_) {
      if (mounted) setState(() => _bgmPlaying = false);
    }
  }

  Future<void> _share() async {
    final inv = _inv!;
    // 사진/일러스트 미첨부 시 확인 팝업 — 없으면 OG 기본 이미지로 공유됨
    final hasShareImage =
        (inv['place_image_url'] as String?)?.isNotEmpty == true ||
        (inv['place_image_enc_path'] as String?)?.isNotEmpty == true;
    if (!hasShareImage) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            '사진/일러스트가 없습니다',
            style: TextStyle(color: kInk),
          ),
          content: const Text(
            '이 초대장에는 사진 또는 일러스트가 첨부되어 있지 않습니다.\n'
            '사진·일러스트 없이 카카오톡으로 전송하시겠습니까?',
            style: TextStyle(color: kInk),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              style: TextButton.styleFrom(foregroundColor: kInk),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('전송하기'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final ref = (inv['slug'] ?? inv['id']) as String;
    // 카카오 스크랩 호환 — 쿼리/프래그먼트 대신 /r/ 경로로 유입 추적 (next.config rewrite → ?ref=)
    // E2EE 키가 이 기기에 있으면 #k= fragment로 함께 전달 (서버 미전송)
    var shareUrl = '$siteUrl/i/$ref/r/$ref';
    final imageKey = await loadImageKey(inv['id'] as String);
    if (imageKey != null) shareUrl = '$shareUrl#k=$imageKey';
    try {
      // 카카오톡 네이티브 공유 — 피드 템플릿으로 사진+제목+설명+링크 직접 전송 (스크랩 지연/타임아웃 회피)
      final description = (inv['description'] as String?)?.trim();
      final info = [
        formatEventAt(inv['event_at'] as String?),
        inv['place_name'] as String? ?? '',
      ].where((s) => s.isNotEmpty).join(' · ');
      final descLines = [
        if (info.isNotEmpty) info,
        if (description != null && description.isNotEmpty) '안내: $description',
      ].join('\n');
      final imageResult = await _kakaoImageUri(inv);
      if (imageResult.cancelled) return; // 취소 — 공유 중단, 상세 화면 유지
      // 카카오 피드 템플릿은 imageUrl이 사실상 필수 — 사진 없는 초대장은
      // OG 기본 이미지로 폴백해 공유가 항상 동작하도록 한다
      final imageUrl =
          imageResult.image ??
          Uri.tryParse('$r2ImageBase/og-default.png');
      // 공유 카운트 증가 (실패해도 공유는 진행)
      unawaited(
        Supabase.instance.client
            .rpc('increment_share_count', params: {'p_invitation': inv['id']})
            .then((_) {}, onError: (_) {}),
      );
      final template = FeedTemplate(
        content: Content(
          title: '[AI 모임 초대방] ${inv['title'] ?? '모임 초대장'}',
          description: descLines.isEmpty ? null : descLines,
          imageUrl: imageUrl,
          link: Link(
            webUrl: Uri.parse(shareUrl),
            mobileWebUrl: Uri.parse(shareUrl),
          ),
        ),
        buttonTitle: '초대장 보기',
      );
      await ShareClient.instance.shareDefault(template: template);
    } catch (e) {
      // 카카오톡 미설치/SDK 실패 시 텍스트 공유 폴백
      final description = (inv['description'] as String?)?.trim();
      final info = [
        formatEventAt(inv['event_at'] as String?),
        inv['place_name'] as String? ?? '',
      ].where((s) => s.isNotEmpty).join(' · ');
      final buffer = StringBuffer('[AI 모임 초대방] ${inv['title']}');
      if (info.isNotEmpty) buffer.write('\n$info');
      if (description != null && description.isNotEmpty) {
        buffer.write('\n안내: $description');
      }
      buffer.write('\n$shareUrl');
      await SharePlus.instance.share(
        ShareParams(text: buffer.toString()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _brandHeader(eventAt: _inv?['event_at'] as String?),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  /// 브랜드 로고 — 화면 끝까지 전체 폭
  /// 로고 아래 카운트다운 카드 좌우에 뒤로가기/관리자 버튼 배치
  Widget _circleIconButton(IconData icon, VoidCallback onPressed) {
    return Material(
      color: Colors.white.withValues(alpha: 0.85),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, size: 20, color: kInk),
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      ),
    );
  }

  /// 참석/미정/불참 응답 버튼 — 선택 시 상태별 색상 표시
  Widget _rsvpButton(
    String value,
    String label,
    IconData icon, {
    required Color bg,
    required Color fg,
    required Color border,
  }) {
    final selected = _response == value;
    return Expanded(
      child: InkWell(
        onTap: _submitting ? null : () => setState(() => _response = value),
        borderRadius: BorderRadius.circular(kRadiusField),
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            color: selected ? bg : kCard,
            borderRadius: BorderRadius.circular(kRadiusField),
            border: Border.all(color: selected ? border : kLine),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? fg : kSubText,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? fg : kText,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 주소 탭 → 카카오맵 주소 검색
  void _openKakaoMapAddress(String address) {
    final url = Uri.tryParse(
      'https://map.kakao.com/?q=${Uri.encodeComponent(address)}',
    );
    if (url != null) {
      unawaited(launchUrl(url, mode: LaunchMode.externalApplication));
    }
  }

  Widget _brandHeader({String? eventAt}) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          if (eventAt != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Stack(
                children: [
                  EventCountdown(eventAt: eventAt),
                  Positioned(
                    left: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _circleIconButton(
                        Icons.arrow_back,
                        () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                  // "..." 관리자 버튼 — 만든 사람에게만 표시 (받은 사람에게는 숨김)
                  if (_isMaker)
                    Positioned(
                      right: 6,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: _circleIconButton(Icons.more_horiz, _openAdmin),
                      ),
                    ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
              child: Row(
                children: [
                  _circleIconButton(
                    Icons.arrow_back,
                    () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  // "..." 관리자 버튼 — 만든 사람에게만 표시
                  if (_isMaker)
                    _circleIconButton(Icons.more_horiz, _openAdmin),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, style: const TextStyle(color: kSubText)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('다시 시도')),
            ],
          ),
        ),
      );
    }
    final inv = _inv!;
    final capacity = inv['capacity'] as int? ?? 0;
    final remaining = (capacity - _attendeeCount).clamp(0, capacity);
    final isFull = remaining <= 0;
    final days = daysUntil(inv['event_at'] as String?);
    final description = inv['description'] as String?;
    final imageUrl = inv['place_image_url'] as String?;

    return RefreshIndicator(
      color: kYellow,
      onRefresh: _load,
      child: ListView(
        // 시스템 하단 내비게이션 바(3버튼 등) 높이만큼 여백 확보 — 공유하기 버튼이 가려지지 않도록
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // 히어로 이미지 — Private(E2EE)은 키 보유 시에만 원본,
          // 키 없으면 비공개 플레이스홀더. Public 이미지만 미리보기 URL 표시.
          if (_showHeroImage || _showPrivatePlaceholder) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusCard),
              child: _decryptedImage != null
                  ? Image.memory(
                      _decryptedImage!,
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    )
                  : _showHeroImage
                      ? Image.network(
                          imageUrl!,
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        )
                      : Container(
                          height: 200,
                          width: double.infinity,
                          color: kLine,
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.lock_outline, size: 36, color: kSubText),
                              SizedBox(height: 8),
                              Text(
                                '비공개 사진',
                                style: TextStyle(color: kSubText, fontSize: 14),
                              ),
                            ],
                          ),
                        ),
            ),
            const SizedBox(height: 16),
          ],
          // 제목 + 상태 뱃지
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  inv['title'] as String? ?? '',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                    color: kText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isFull)
                const StatusBadge(text: '정원 마감', color: kDanger)
              else if (days >= 0 && days <= 7)
                StatusBadge(text: 'D-$days', color: Colors.blue.shade700),
            ],
          ),
          // 안내 메시지 — 별도 라벨
          if (description != null && description.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              '안내',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: kSubText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: const TextStyle(fontSize: 15, height: 1.6, color: kText),
            ),
          ],
          const SizedBox(height: 16),
          // 정보 불릿 카드
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoBullet(
                  label: '일시',
                  value: formatEventAt(inv['event_at'] as String?),
                ),
                InfoBullet(
                  label: '장소',
                  value: inv['place_name'] as String? ?? '-',
                ),
                if ((inv['place_address'] as String?)?.isNotEmpty ?? false)
                  InfoBullet(
                    label: '주소',
                    value: inv['place_address'] as String,
                    onTap: () => _openKakaoMapAddress(
                      inv['place_address'] as String,
                    ),
                  ),
                InfoBullet(
                  label: '정원',
                  value: '선착순 $capacity석 (현재 남은 자리: $remaining석)',
                ),
              ],
            ),
          ),
          // 카카오맵에서 장소 보기 — 좌표 핀 → 장소명 검색 → 주소 검색
          if (((inv['place_address'] as String?)?.isNotEmpty ?? false) ||
              (inv['place_name'] as String?)?.isNotEmpty == true ||
              inv['place_lat'] != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () {
                final name = inv['place_name'] as String? ?? '';
                final lat = inv['place_lat'];
                final lng = inv['place_lng'];
                final address = inv['place_address'] as String? ?? '';
                // 폴백 순서: 장소명 → 주소 (부정확한 주소보다 상호명이 정확)
                final query = name.isNotEmpty ? name : address;
                final String mapUrl;
                if (lat != null && lng != null) {
                  mapUrl =
                      'https://map.kakao.com/link/map/${Uri.encodeComponent(name.isNotEmpty ? name : '장소')},$lat,$lng';
                } else {
                  mapUrl =
                      'https://map.kakao.com/?q=${Uri.encodeComponent(query)}';
                }
                final url = Uri.tryParse(mapUrl);
                if (url != null) {
                  unawaited(
                    launchUrl(url, mode: LaunchMode.externalApplication),
                  );
                }
              },
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text('카카오맵에서 보기'),
            ),
            // 좌표 미확보 시 — 검색 결과가 부정확할 수 있어 직접 검색 안내
            if (inv['place_lat'] == null || inv['place_lng'] == null)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  '카카오맵에서 장소를 직접 검색해 주세요.',
                  style: TextStyle(fontSize: 11, color: kSubText),
                ),
              ),
          ],
          // 음식점 홈페이지 링크 버튼
          if ((inv['place_url'] as String?)?.isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: kInk,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () {
                final url = Uri.tryParse(inv['place_url'] as String);
                if (url != null) {
                  unawaited(
                    launchUrl(url, mode: LaunchMode.externalApplication),
                  );
                }
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('홈페이지 바로가기'),
            ),
          ],
          const SizedBox(height: 14),
          // 참석 현황 카드
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      '참석 현황',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '$_attendeeCount / $capacity명',
                      style: const TextStyle(color: kSubText, fontSize: 14),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: capacity > 0
                        ? (_attendeeCount / capacity).clamp(0.0, 1.0)
                        : 0,
                    minHeight: 8,
                    backgroundColor: kLine,
                    valueColor: AlwaysStoppedAnimation(
                      isFull ? kDanger : kYellow,
                    ),
                  ),
                ),
                if (_responses.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  // E2EE 응답은 개인키 보유 기기에서만 복호화 표시 —
                  // 그 외(암호문만 있는 행)는 목록에 노출하지 않음
                  for (var i = 0; i < _responses.length; i++)
                    if (_displayResponse(i) case final d?)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 16,
                              color: kSubText,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d['a']!,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  if ((d['m'] ?? '').isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: Text(
                                        '💬 ${d['m']}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: kSubText,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if ((_repeatCounts[d['a']!] ?? 0) > 1)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  '${_repeatCounts[d['a']!]}회',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.blue.shade700,
                                  ),
                                ),
                              ),
                            Text(
                              switch (d['s']) {
                                'attend' => '참석',
                                'maybe' => '미정',
                                _ => '불참',
                              },
                              style: TextStyle(
                                fontSize: 13,
                                color: d['s'] == 'attend'
                                    ? Colors.green.shade700
                                    : kSubText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 링크 잠금 — 응답/공유 숨기고 안내만 표시 (관리자는 "..."에서 해제)
          if (inv['locked'] == true)
            const AppCard(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text('🔒', style: TextStyle(fontSize: 28)),
                    SizedBox(height: 8),
                    Text(
                      '이 초대장은 잠겨 있습니다',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '주최자가 링크를 일시 중지했습니다.\n다시 열리면 이 링크로 확인할 수 있습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: kSubText),
                    ),
                  ],
                ),
              ),
            )
          else ...[
          // 응답 카드 — 만든 사람에게는 숨김 (본인 초대에 응답할 필요 없음)
          if (!_isMaker) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '참석 응답',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                if ((_inv?['response_pubkey'] as String?)?.isNotEmpty ??
                    false) ...[
                  const SizedBox(height: 6),
                  const Text(
                    '🔒 별명·참석 여부·메시지는 암호화되어 초대자에게만 공개됩니다.',
                    style: TextStyle(fontSize: 12, color: kSubText),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _nameController,
                  decoration: fieldDecoration(
                    ((_inv?['response_pubkey'] as String?)?.isNotEmpty ??
                            false)
                        ? '별명'
                        : '이름',
                  ),
                ),
                if ((_inv?['response_pubkey'] as String?)?.isNotEmpty ??
                    false) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _msgController,
                    decoration: fieldDecoration('메시지 (선택)'),
                    maxLength: 200,
                    maxLines: 2,
                  ),
                ],
                const SizedBox(height: 12),
                // 참석/미정/불참 — 상태별 색상 (참석=노랑, 미정=주황, 불참=빨강)
                Row(
                  children: [
                    _rsvpButton(
                      'attend',
                      '참석',
                      Icons.check,
                      bg: kYellow,
                      fg: kInk,
                      border: kYellowDark,
                    ),
                    const SizedBox(width: 8),
                    _rsvpButton(
                      'maybe',
                      '미정',
                      Icons.help_outline,
                      bg: const Color(0xFFFB923C),
                      fg: Colors.white,
                      border: const Color(0xFFEA8A2A),
                    ),
                    const SizedBox(width: 8),
                    _rsvpButton(
                      'decline',
                      '불참',
                      Icons.close,
                      bg: kDanger,
                      fg: Colors.white,
                      border: const Color(0xFFB93A3A),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton(
                  style: primaryButtonStyle(),
                  onPressed: (_submitting || _response.isEmpty || isFull)
                      ? null
                      : () => _submitResponse(_response),
                  child: Text(_submitting ? '등록 중...' : '응답 보내기'),
                ),
                if (isFull)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      '정원이 마감되었습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kDanger, fontSize: 13),
                    ),
                  ),
                if (_responseMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _responseMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.green, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ],
          // 배경음악 — 초대장에 BGM이 설정된 경우만 표시 (탭으로 재생/정지)
          if (bgmUrl(_inv?['bgm'] as String?) != null) ...[
            OutlinedButton.icon(
              onPressed: _toggleBgm,
              icon: Icon(
                _bgmPlaying
                    ? Icons.pause_circle_outline
                    : Icons.music_note_outlined,
                size: 18,
              ),
              label: Text(
                _bgmPlaying
                    ? '음악 정지'
                    : '🎵 ${bgmTracks.firstWhere((t) => t.id == _inv?['bgm'], orElse: () => bgmTracks.first).label} 듣기',
              ),
              style: secondaryButtonStyle(),
            ),
            const SizedBox(height: 14),
          ],
          // 공유 버튼
          OutlinedButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
            label: const Text('공유하기'),
            style: secondaryButtonStyle(),
          ),
          // 카카오톡 대량전송용 인사말 복사 — 이 기기에서 만든 초대장만 표시
          if (_isMaker) ...[
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '카카오톡 대량전송을 위한 인사말 복사',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '카카오톡에 직접 붙여넣을 메시지입니다. 링크가 자동 포함됩니다.',
                    style: TextStyle(fontSize: 12, color: kSubText),
                  ),
                  const SizedBox(height: 10),
                  // AI 추천 — 키워드 입력 + 생성 문구 칩 (탭하면 인사말에 삽입)
                  TextField(
                    controller: _shareKeyword,
                    onChanged: _onShareKeywordChanged,
                    decoration: fieldDecoration(
                      '인사말 키워드 (선택)',
                      hint: '예: 삼겹살, 불꽃놀이, 감성적인 밤',
                    ),
                  ),
                  if (_shareGreetingsLoading)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        '✨ AI 추천 문구 생성 중…',
                        style: TextStyle(color: kSubText, fontSize: 12),
                      ),
                    ),
                  if (_shareGreetings.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _shareGreetings.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final g = _shareGreetings[i];
                          return SizedBox(
                            width: 220,
                            child: ActionChip(
                              label: Text(
                                g,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () => _applyShareGreeting(g),
                              visualDensity: VisualDensity.compact,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _shareMsg,
                    maxLines: 7,
                    minLines: 5,
                    decoration: fieldDecoration('인사말'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _shareMsg.text),
                      );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('인사말이 복사되었습니다.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('인사말 복사'),
                    style: secondaryButtonStyle(),
                  ),
                ],
              ),
            ),
          ],
          ],
        ],
      ),
    );
  }
}

/// 이벤트 시작까지 남은 시간을 1초 단위로 갱신하는 카운트다운 (오픈런)
class EventCountdown extends StatefulWidget {
  const EventCountdown({super.key, required this.eventAt});

  final String eventAt;

  @override
  State<EventCountdown> createState() => _EventCountdownState();
}

class _EventCountdownState extends State<EventCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = DateTime.tryParse(widget.eventAt);
    if (event == null) return const SizedBox.shrink();
    final diff = event.difference(DateTime.now());

    final String digits;
    final String label;
    final bool pulse;
    if (diff.isNegative) {
      digits = '00:00:00';
      label = '시작 시간이 지났습니다';
      pulse = false;
    } else {
      final days = diff.inDays;
      final h = diff.inHours.remainder(24);
      final m = diff.inMinutes.remainder(60);
      final s = diff.inSeconds.remainder(60);
      final hhmmss =
          '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
      digits = days > 0 ? 'D-$days  $hhmmss' : hhmmss;
      label = days > 0 ? '시작까지' : '';
      pulse = diff.inHours < 1;
    }

    // 회색 톤 통일 — 숫자 kSubText, 배경 kLine, 1시간 이내만 점멸
    const digitColor = kSubText;
    const bgColor = kLine;

    // 매초 리빌드되므로 초 단위 홀짝으로 점멸 효과
    final dimmed = pulse && DateTime.now().second.isOdd;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            if (label.isNotEmpty) ...[
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: digitColor.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 2),
            ],
            AnimatedOpacity(
              duration: const Duration(milliseconds: 400),
              opacity: dimmed ? 0.45 : 1.0,
              child: Text(
                digits,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: digitColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
