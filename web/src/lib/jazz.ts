// 재즈 연주(듣기 전용) 카탈로그 — R2 `jazz/tracks.json` + `jazz/<id>.mp3`.
// Mixkit/Incompetech 무료 라이선스 소스. app/lib/jazz.dart와 동일 스키마/URL 유지.

export interface JazzTrack {
  id: string;
  title: string;
  artist: string;
  length: string;
}

const R2_PUBLIC_BASE = "https://img.thinkthenrun.com";

export const JAZZ_TRACKS_URL = `${R2_PUBLIC_BASE}/jazz/tracks.json`;

export function jazzUrl(id: string): string {
  return `${R2_PUBLIC_BASE}/jazz/${id}.mp3`;
}
