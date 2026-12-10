import 'package:material_ui/material_ui.dart';

import '../jazz.dart';
import '../jazz_player.dart';
import '../theme.dart';

/// 재즈 연주 — 듣기 전용 100곡 목록 (R2 jazz/ 카탈로그)
/// 초대장 BGM과 무관한 독립 감상 기능. 재생은 JazzPlayer 싱글턴이 담당해
/// 이 화면을 벗어나도(초대장 작성 중 등) 음악이 계속 재생된다.
class JazzScreen extends StatefulWidget {
  const JazzScreen({super.key});

  @override
  State<JazzScreen> createState() => _JazzScreenState();
}

class _JazzScreenState extends State<JazzScreen> {
  List<JazzTrack>? _tracks;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    // 자동 다음 곡 재생용 카탈로그를 플레이어에도 공유
    JazzPlayer.instance.ensureLoaded();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final tracks = await fetchJazzTracks();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (tracks == null) {
        _error = '음악 목록을 불러오지 못했습니다. 잠시 후 다시 시도해주세요.';
      } else {
        _tracks = tracks;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(title: const Text('🎷 재즈 연주')),
      body: _buildBody(),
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
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: kSubText, fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('다시 시도')),
            ],
          ),
        ),
      );
    }
    final tracks = _tracks ?? const <JazzTrack>[];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Row(
            children: [
              const Text(
                '재즈 연주곡',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: kInk,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${tracks.length}곡',
                style: const TextStyle(fontSize: 12, color: kSubText),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '곡을 탭하면 재생됩니다. 다른 화면으로 이동해도 계속 재생됩니다.',
              style: TextStyle(fontSize: 11, color: kSubText),
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              16 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            itemCount: tracks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final t = tracks[i];
              return ListenableBuilder(
                listenable: JazzPlayer.instance,
                builder: (context, _) {
                  final p = JazzPlayer.instance;
                  final current = p.track;
                  final playing = current?.id == t.id && p.playing;
                  return Material(
                    color: kCard,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => p.toggle(t),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: playing ? kYellow : kLine,
                            width: playing ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: playing
                                  ? const Icon(
                                      Icons.equalizer,
                                      color: kYellow,
                                      size: 20,
                                    )
                                  : current?.id == t.id && p.loading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      '${i + 1}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: kSubText,
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: playing ? kInk : kText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${t.artist} · ${t.length}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: kSubText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              playing
                                  ? Icons.pause_circle_filled
                                  : Icons.play_circle_outline,
                              color: playing ? kYellow : kSubText,
                              size: 30,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
