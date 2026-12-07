// 초대장 배경음악(BGM) 카탈로그 — Cloudflare R2 `wslrun-images/bgm/`의 mp3.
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

// R2 공개 URL base — src/lib/r2.ts의 R2_PUBLIC_BASE와 동일 값 (공개 정보)
const R2_PUBLIC_BASE = "https://img.thinkthenrun.com";

export function bgmUrl(id: string | null | undefined): string | null {
  if (!id || !BGM_TRACKS.some((t) => t.id === id)) return null;
  return `${R2_PUBLIC_BASE}/bgm/${id}.mp3`;
}

// 트랙별 분위기 키워드 — 카테고리/인사말 키워드와 매칭해 자동 추천
const BGM_SUGGEST_KEYWORDS: Record<string, string[]> = {
  "happy-birthday": ["생일", "birthday", "돌잔치", "환갑"],
  "jazz-club": ["회식", "술", "카페", "브런치", "와인", "술집", "이자카야"],
  "upbeat-music": ["스포츠", "운동", "축구", "농구", "동호회", "러닝", "마라톤"],
  "upbeat-corporate": ["연말", "크리스마스", "파티", "동창회", "송년회"],
  "garden-party": ["파티", "피크닉", "소풍", "가든", "당일치기", "야유회", "룸파티"],
  "family-picnic": ["소풍", "피크닉", "가족", "어린이", "보드게임", "캠핑", "나들이"],
  "melody-of-nature": ["캠핑", "등산", "트레킹", "자연", "당일치기", "한강", "드라이브"],
  "acoustic-background": ["독서", "카페", "브런치", "소규모", "모임", "차", "티타임"],
  exhibition: ["전시", "공연", "영화", "독서", "갤러리", "미술관", "전시회"],
  "violins-in-the-mist": ["크리스마스", "연말", "로맨틱", "감성", "결혼", "프로포즈", "발렌타인"],
};

// 카테고리+키워드 텍스트에서 가장 어울리는 BGM 트랙 id 추천.
// 매칭 없으면 무난한 잔잔한 어쿠스틱 반환 (항상 SOMETHING 선택).
export function suggestBgm(context: string): string {
  const text = context.toLowerCase();
  let best = "acoustic-background";
  let bestScore = 0;
  for (const [id, kws] of Object.entries(BGM_SUGGEST_KEYWORDS)) {
    const score = kws.reduce((s, k) => s + (text.includes(k) ? 1 : 0), 0);
    if (score > bestScore) {
      bestScore = score;
      best = id;
    }
  }
  return best;
}
