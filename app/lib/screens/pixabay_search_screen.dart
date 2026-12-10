import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../util.dart';

/// Pixabay 실사 사진 검색 화면 — 키워드 검색 → 썸네일 그리드 → 선택 시
/// {id, thumb, full} 맵을 pop으로 반환 (웹 PixabayPicker와 동일 정책)
class PixabaySearchScreen extends StatefulWidget {
  const PixabaySearchScreen({super.key});

  @override
  State<PixabaySearchScreen> createState() => _PixabaySearchScreenState();
}

class _PixabaySearchScreenState extends State<PixabaySearchScreen> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _photos = [];
  int _total = 0;
  int _page = 1;
  bool _loading = false;
  bool _searched = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _search(int page, {String? q}) async {
    final kw = (q ?? _query.text).trim();
    if (kw.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = HttpClient();
      final uri = Uri.parse(
        '$siteUrl/api/pixabay-search'
        '?q=${Uri.encodeComponent(kw)}&per_page=24&page=$page',
      );
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await utf8.decoder.bind(res).join();
      client.close();
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (!mounted) return;
      if (data['ok'] != true) {
        setState(() {
          _error = (data['error'] as String?) ?? '검색에 실패했습니다';
          if (page == 1) _photos = [];
        });
        return;
      }
      final hits = (data['photos'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      setState(() {
        _photos = page == 1 ? hits : [..._photos, ...hits];
        _total = (data['total'] as num?)?.toInt() ?? 0;
        _page = page;
        _searched = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = '검색에 실패했습니다. 네트워크를 확인해주세요.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _pick(Map<String, dynamic> photo) {
    Navigator.of(context).pop(photo);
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
          '🖼️ Pixabay에서 사진 찾기',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          // 검색창
          Container(
            color: kCard,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _search(1),
                    decoration: fieldDecoration(
                      null,
                      hint: '검색어 입력 (예: 카페, 공원, 맛집)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _loading || _query.text.trim().isEmpty
                      ? null
                      : () => _search(1),
                  style: FilledButton.styleFrom(
                    backgroundColor: kYellow,
                    foregroundColor: kInk,
                    minimumSize: const Size(64, 48),
                  ),
                  child: Text(_loading ? '…' : '검색'),
                ),
              ],
            ),
          ),
          // 결과
          Expanded(
            child: _buildBody(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: kDanger, fontSize: 13),
          ),
        ),
      );
    }
    if (!_searched && !_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '장소나 분위기 키워드로 실사 사진을 검색하세요.\n(예: 카페, 캠핑, 맛집, 공원)',
            textAlign: TextAlign.center,
            style: TextStyle(color: kSubText, fontSize: 12, height: 1.6),
          ),
        ),
      );
    }
    if (_photos.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return GridView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        12,
        12,
        12,
        12 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: _photos.length + (_photos.length < _total ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= _photos.length) {
          return GestureDetector(
            onTap: _loading ? null : () => _search(_page + 1),
            child: Container(
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: kLine),
              ),
              child: Center(
                child: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        '더 보기\n(${_photos.length}/$_total)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 10,
                          color: kSubText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          );
        }
        final p = _photos[i];
        final thumb = p['thumb'] as String? ?? '';
        return GestureDetector(
          onTap: () => _pick(p),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (thumb.isNotEmpty)
                  Image.network(
                    thumb,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, progress) =>
                        progress == null
                            ? child
                            : Container(color: kLine),
                    errorBuilder: (_, _, _) => Container(
                      color: kLine,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: kSubText,
                      ),
                    ),
                  )
                else
                  Container(
                    color: kLine,
                    child: const Icon(
                      Icons.image_outlined,
                      color: kSubText,
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: Colors.black54,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: const Text(
                      '선택',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
