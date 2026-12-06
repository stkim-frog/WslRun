import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../util.dart';

/// AI 장소 이미지 스튜디오 탭 — 테마+문구로 생성하고 갤러리에서
/// 이전 생성물을 골라 만들기 탭으로 전달 (onUse 콜백)
class AiImageScreen extends StatefulWidget {
  const AiImageScreen({super.key, required this.onUse});

  /// 갤러리 이미지를 '초대장에 사용'으로 선택했을 때 호출
  final void Function(String imageUrl) onUse;

  @override
  State<AiImageScreen> createState() => _AiImageScreenState();
}

class _AiImageScreenState extends State<AiImageScreen> {
  static const _bucket = 'place-images';
  static const _aiPrefix = 'ai/';

  static const _themes = {
    'warm': '따뜻한 모임',
    'minimal': '미니멀',
    'festive': '화려한 축제',
    'dreamy': '감성적인',
    'modern': '모던한 모임',
  };

  final _phrase = TextEditingController();
  final _title = TextEditingController();
  String _theme = 'warm';
  bool _generating = false;
  String? _error;
  String? _latest;
  List<String> _gallery = [];
  bool _galleryLoading = true;

  @override
  void initState() {
    super.initState();
    _loadGallery();
  }

  @override
  void dispose() {
    _phrase.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _loadGallery() async {
    try {
      final client = Supabase.instance.client;
      final res = await client.storage.from(_bucket).list(
        path: _aiPrefix,
        searchOptions: const SearchOptions(
          limit: 48,
          sortBy: SortBy(column: 'created_at', order: 'desc'),
        ),
      );
      final urls = res
          .where(
            (f) =>
                f.name.endsWith('.jpg') ||
                f.name.endsWith('.jpeg') ||
                f.name.endsWith('.png'),
          )
          .map(
            (f) => client.storage
                .from(_bucket)
                .getPublicUrl('$_aiPrefix${f.name}'),
          )
          .toList();
      if (mounted) setState(() => _gallery = urls);
    } catch (_) {
      // 목록 조회 실패는 무시 — 생성 기능은 그대로 사용 가능
    } finally {
      if (mounted) setState(() => _galleryLoading = false);
    }
  }

  /// AI 이미지 생성 — /api/generate-image (Cloudflare Workers AI)
  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
      _latest = null;
    });
    try {
      final client = HttpClient();
      final req = await client.postUrl(
        Uri.parse('$siteUrl/api/generate-image'),
      );
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'theme': _theme,
          'phrase': _phrase.text.trim(),
          'title': _title.text.trim(),
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] == true && data['url'] is String) {
        setState(() => _latest = data['url'] as String);
        await _loadGallery();
      } else {
        setState(
          () => _error = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = '이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '✨ AI 장소 이미지',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _theme,
                      decoration: fieldDecoration(null),
                      items: [
                        for (final e in _themes.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) => setState(() => _theme = v ?? 'warm'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _title,
                      decoration: fieldDecoration(
                        null,
                        hint: '모임 이름 (선택)',
                      ),
                      maxLength: 60,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phrase,
                decoration: fieldDecoration(
                  null,
                  hint: '분위기/장면 묘사 (선택, 예: 따뜻한 저녁 식사)',
                ),
                maxLength: 100,
              ),
              const SizedBox(height: 10),
              FilledButton(
                style: primaryButtonStyle(),
                onPressed: _generating ? null : _generate,
                child: Text(_generating ? '생성 중... (10~30초)' : 'AI 이미지 생성'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: kDanger, fontSize: 13),
                  ),
                ),
              if (_latest != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(kRadiusField),
                  child: Image.network(
                    _latest!,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  style: primaryButtonStyle(),
                  onPressed: () => widget.onUse(_latest!),
                  child: const Text('이 이미지로 초대장 만들기'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '생성된 이미지 (${_gallery.length})',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 8),
        if (_galleryLoading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_gallery.isEmpty)
          const Text(
            '아직 생성된 이미지가 없습니다.',
            style: TextStyle(color: kSubText, fontSize: 13),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            itemCount: _gallery.length,
            itemBuilder: (_, i) => GestureDetector(
              onTap: () => widget.onUse(_gallery[i]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  _gallery[i],
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: kLine,
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          '갤러리 이미지를 탭하면 만들기 탭으로 이동해 초대장에 적용됩니다.',
          style: TextStyle(color: kSubText, fontSize: 11),
        ),
      ],
    );
  }
}
