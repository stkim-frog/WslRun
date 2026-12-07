// 초대장 배경음악(BGM) 카탈로그 — Supabase Storage `bgm` public 버킷의 mp3.
// Pixabay Content License 음원 (출처 표기 불필요, 상업적 사용 가능).
// invitation.bgm 컬럼에는 track id가 저장되고, 재생 시 이 매핑으로 URL을 해석한다.

export interface BgmTrack {
  id: string;
  label: string;
}

export const BGM_TRACKS: BgmTrack[] = [
  { id: "acoustic-background", label: "잔잔한 어쿠스틱" },
  { id: "melody-of-nature", label: "맑은 자연의 멜로디" },
  { id: "violins-in-the-mist", label: "감성적인 바이올린" },
  { id: "upbeat-corporate", label: "경쾌한 팝" },
  { id: "upbeat-music", label: "신나는 비트" },
  { id: "jazz-club", label: "한잔의 재즈" },
  { id: "garden-party", label: "가든 파티" },
  { id: "family-picnic", label: "가족 소풍" },
  { id: "exhibition", label: "전시회 산책" },
  { id: "happy-birthday", label: "생일 축하" },
];

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL ?? "";

export function bgmUrl(id: string | null | undefined): string | null {
  if (!id || !BGM_TRACKS.some((t) => t.id === id)) return null;
  return `${SUPABASE_URL}/storage/v1/object/public/bgm/${id}.mp3`;
}
