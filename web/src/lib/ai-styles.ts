// AI 스튜디오 카탈로그 — 카테고리/화풍/이미지 매체 공용 상수
// ai-studio.tsx와 /ai-pool 페이지가 공유한다.

export const AI_CATEGORIES: string[] = [
  "🎄 크리스마스", "🍻 팀 회식", "🥂 연말 파티", "🎂 생일 축하", "🏃 동호회 모임",
  "🍱 소풍/피크닉", "⛺ 캠핑", "🥾 등산/트레킹", "🎬 영화 감상", "🎲 보드게임",
  "☕ 브런치/카페", "⚽ 운동/스포츠", "🎨 전시회/공연", "🏖️ 당일치기", "📚 독서모임",
  "💍 결혼식/청첩장", "👶 돌잔치/회혼잔치", "🎓 입학/졸업식",
  "🎊 개업/기념식", "💐 기념일 파티",
  "✨ 기타",
];

export const AI_STYLES: { value: string; label: string }[] = [
  { value: "warm", label: "따뜻한 일러스트" },
  { value: "minimal", label: "미니멀 플랫" },
  { value: "dreamy", label: "감성 수채화" },
  { value: "modern", label: "모던 지오메트릭" },
  { value: "festive", label: "화려한 축제" },
  { value: "vintage", label: "빈티지 포스터" },
  { value: "japanese", label: "일본풍 일러스트" },
  { value: "oil", label: "유화풍" },
  { value: "line", label: "라인 아트" },
  { value: "cute", label: "귀여운 캐릭터" },
  { value: "neon", label: "네온 사이버" },
  { value: "clay", label: "클레이 공예" },
  { value: "pixel", label: "픽셀 아트" },
  { value: "sketch", label: "연필 스케치" },
  { value: "pop", label: "팝아트" },
  { value: "blueprint", label: "블루프린트" },
  { value: "webtoon", label: "만화풍" },
  { value: "render3d", label: "3D 일러스트" },
  { value: "papercut", label: "페이퍼컷" },
  { value: "chalk", label: "칠판 아트" },
];

// 이미지 매체 선택 — 일러스트(기본) / 실사 사진
export const AI_IMAGE_STYLES: { value: string; label: string }[] = [
  { value: "illustration", label: "🎨 일러스트" },
  { value: "photo", label: "📷 실사 사진" },
];

/** '🎄 크리스마스' → '크리스마스' (이모지/기호 접두 제거) */
export function aiCategoryKey(category: string): string {
  return category.replace(/^[^\w가-힣]+/u, "");
}
