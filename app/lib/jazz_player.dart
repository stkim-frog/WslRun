import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'jazz.dart';

/// 재즈 연주 전역 플레이어 — 싱글턴.
/// JazzScreen을 벗어나도 재생이 유지되어 초대장 작성 등 다른 화면에서
/// 백그라운드로 계속 들을 수 있다. 앱 생명주기 동안 유지 (dispose 없음).
class JazzPlayer extends ChangeNotifier {
  JazzPlayer._() {
    _player.onPlayerComplete.listen((_) => _playNext());
  }

  static final JazzPlayer instance = JazzPlayer._();

  final AudioPlayer _player = AudioPlayer();
  // onPlayerComplete 구독은 플레이어 생명주기(=앱)와 동일 — 별도 해제 불필요

  List<JazzTrack> _tracks = const [];
  JazzTrack? _track;
  bool _playing = false;
  bool _loading = false;

  List<JazzTrack> get tracks => _tracks;
  JazzTrack? get track => _track;
  bool get playing => _playing;
  bool get loading => _loading;

  /// 카탈로그 로드 — 자동 다음 곡 재생용. 이미 로드됐으면 무시.
  Future<void> ensureLoaded() async {
    if (_tracks.isNotEmpty) return;
    final tracks = await fetchJazzTracks();
    if (tracks != null && tracks.isNotEmpty) {
      _tracks = tracks;
      notifyListeners();
    }
  }

  /// 곡 탭 — 같은 곡이면 재생/일시정지 토글, 다른 곡이면 교체 재생
  Future<void> toggle(JazzTrack t) async {
    if (_track?.id == t.id) {
      if (_playing) {
        await _player.pause();
      } else {
        await _player.resume();
      }
      _playing = !_playing;
      notifyListeners();
      return;
    }
    await play(t);
  }

  Future<void> play(JazzTrack t) async {
    _loading = true;
    notifyListeners();
    try {
      await _player.stop();
      await _player.play(UrlSource(jazzUrl(t.id)));
      _track = t;
      _playing = true;
    } catch (_) {
      _track = null;
      _playing = false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> pause() async {
    if (!_playing) return;
    await _player.pause();
    _playing = false;
    notifyListeners();
  }

  Future<void> stop() async {
    await _player.stop();
    _track = null;
    _playing = false;
    notifyListeners();
  }

  Future<void> _playNext() async {
    if (_track == null || _tracks.isEmpty) return;
    final idx = _tracks.indexWhere((t) => t.id == _track!.id);
    final next = idx >= 0 && idx + 1 < _tracks.length ? _tracks[idx + 1] : null;
    if (next != null) {
      await play(next);
    } else {
      _track = null;
      _playing = false;
      notifyListeners();
    }
  }
}
