// AI 스튜디오 카탈로그 — 카테고리/화풍/이미지 매체 공용 상수
// ai-studio.tsx와 /ai-pool 페이지가 공유한다.

// 기본 카테고리 순서 — 상시 수요 높은 순 → 취미/활동 → 격식/가족 행사 →
// 시즌 한정(크리스마스/연말파티). 월별 부스트는 orderedCategories() 참조.
export const AI_CATEGORIES: string[] = [
  "🎂 생일 축하", "🍻 팀 회식", "💐 기념일 파티", "🏃 동호회 모임",
  "☕ 브런치/카페", "🎲 보드게임", "🍱 소풍/피크닉", "⛺ 캠핑",
  "🥾 등산/트레킹", "🎬 영화 감상", "⚽ 운동/스포츠", "🎨 전시회/공연",
  "🏖️ 당일치기", "🧳 여행", "📚 독서모임",
  "💍 결혼식/청첩장", "👶 돌잔치/회혼잔치", "🎓 입학/졸업식", "🎊 개업/기념식",
  "🎄 크리스마스", "🥂 연말 파티",
];

// 월별 카테고리 부스트 — 해당 월 관련 카테고리를 목록 앞쪽으로 끌어올린다.
// (한국 주요 행사/시즌 기준. 나머지 카테고리는 AI_CATEGORIES 기본 순서 유지)
export const MONTH_BOOST: Record<number, string[]> = {
  1: ["🥂 연말 파티"], // 새해 모임/송년 여운
  2: ["💐 기념일 파티", "🎓 입학/졸업식"], // 발렌타인·화이트데이, 신학기/졸업 준비
  3: ["🎓 입학/졸업식", "🍱 소풍/피크닉"], // 입학식·졸업식 성수기, 봄 나들이
  4: ["🍱 소풍/피크닉", "⛺ 캠핑"], // 봄소풍/봄캠핑 시즌
  5: ["👶 돌잔치/회혼잔치", "🎂 생일 축하"], // 가정의 달·어린이날·어버이날
  6: ["🏃 동호회 모임", "⚽ 운동/스포츠"], // 본격 운동 시즌
  7: ["🏖️ 당일치기", "⛺ 캠핑", "🧳 여행"], // 여름휴가/바다/여행 시즌
  8: ["⛺ 캠핑", "🏖️ 당일치기", "🧳 여행"], // 성수기 캠핑/휴가/여행
  9: ["🥾 등산/트레킹", "🎬 영화 감상"], // 단풍 시작, 영화 관람 시즌
  10: ["🥾 등산/트레킹", "🎨 전시회/공연"], // 단풍 절정, 전시·공연 시즌
  11: ["🎄 크리스마스", "🥂 연말 파티", "🎂 생일 축하"], // 크리스마스 준비, 수능, 연말모임
  12: ["🎄 크리스마스", "🥂 연말 파티"], // 크리스마스/송년회 성수기
};

/** 월별 부스트를 반영한 카테고리 순서 — 칩/필터/예시 정렬에 공통 사용.
 *  month는 useCurrentMonth()로 주입 (prerender 중 new Date() 금지). */
export function orderedCategories(month: number): string[] {
  const boost = (MONTH_BOOST[month] ?? []).filter((c) =>
    AI_CATEGORIES.includes(c),
  );
  const rest = AI_CATEGORIES.filter((c) => !boost.includes(c));
  return [...boost, ...rest];
}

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

/** 예시 문구 선두 이모지 → 해당 카테고리의 월별 정렬 순위 (없으면 끝) */
export function exampleRank(example: string, month: number): number {
  const emoji = example.match(/^(\S+)/)?.[1] ?? "";
  const idx = orderedCategories(month).findIndex((c) => c.startsWith(emoji));
  return idx === -1 ? Number.MAX_SAFE_INTEGER : idx;
}

// 참고: useCurrentMonth() 훅은 ./use-current-month.ts — 서버 라우트(ai-compose)가
// 이 모듈을 import하므로 React 훅을 여기 두면 안 된다.
