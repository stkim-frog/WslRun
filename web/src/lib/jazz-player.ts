import type { JazzTrack } from "@/lib/jazz";
import { jazzUrl } from "@/lib/jazz";

// 재즈 연주 전역 플레이어 — 모듈 싱글턴.
// /jazz 페이지를 벗어나도(초대장 작성 중 등) 재생이 유지된다.
// React 연동은 useSyncExternalStore용 subscribe/getSnapshot 제공.

export interface JazzPlayerState {
  track: JazzTrack | null;
  playing: boolean;
  loading: boolean;
}

let audio: HTMLAudioElement | null = null;
let tracks: JazzTrack[] = [];
let state: JazzPlayerState = { track: null, playing: false, loading: false };
const listeners = new Set<() => void>();

function emit(patch: Partial<JazzPlayerState>) {
  state = { ...state, ...patch };
  listeners.forEach((l) => l());
}

export function subscribeJazz(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export function getJazzState(): JazzPlayerState {
  return state;
}

export function setJazzCatalog(list: JazzTrack[]) {
  if (tracks.length === 0 && list.length > 0) tracks = list;
}

function ensureAudio(): HTMLAudioElement {
  if (!audio) {
    audio = new Audio();
    audio.preload = "none";
    audio.addEventListener("ended", () => {
      const idx = tracks.findIndex((t) => t.id === state.track?.id);
      const next = tracks[idx + 1];
      if (next) void jazzPlay(next);
      else emit({ track: null, playing: false });
    });
  }
  return audio;
}

export async function jazzToggle(t: JazzTrack) {
  if (state.track?.id === t.id) {
    const a = ensureAudio();
    if (state.playing) {
      a.pause();
      emit({ playing: false });
    } else {
      await a.play().catch(() => emit({ playing: false }));
      emit({ playing: true });
    }
    return;
  }
  await jazzPlay(t);
}

export async function jazzPlay(t: JazzTrack) {
  const a = ensureAudio();
  emit({ loading: true });
  a.src = jazzUrl(t.id);
  try {
    await a.play();
    emit({ track: t, playing: true, loading: false });
  } catch {
    emit({ track: null, playing: false, loading: false });
  }
}

export function jazzPause() {
  audio?.pause();
  emit({ playing: false });
}

export function jazzStop() {
  audio?.pause();
  if (audio) audio.removeAttribute("src");
  emit({ track: null, playing: false, loading: false });
}
