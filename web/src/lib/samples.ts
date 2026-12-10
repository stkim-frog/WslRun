// 홈 화면 "테마별 미리보기" 샘플 초대장 매핑.
// /api/seed-samples(Pixabay 실사) + /api/seed-ai-samples(AI 일러스트)가
// 생성한 invitation.slug ↔ 카테고리 연결.
// kind: "photo"=Pixabay 실사, "ai"=AI 일러스트, "ai-photo"=AI 실사사진
export interface SampleRef {
  category: string;
  slug: string;
  kind: "photo" | "ai" | "ai-photo";
}

export const SAMPLE_INVITATIONS: SampleRef[] = [
  { category: "🎄 크리스마스", slug: "오이-910", kind: "photo" },
  { category: "🎄 크리스마스", slug: "연근-483", kind: "ai" },
  { category: "🍻 팀 회식", slug: "가지-037", kind: "photo" },
  { category: "🍻 팀 회식", slug: "양배추-825", kind: "ai" },
  { category: "🥂 연말 파티", slug: "콜리플라워-737", kind: "photo" },
  { category: "🥂 연말 파티", slug: "깻잎-749", kind: "ai" },
  { category: "🎂 생일 축하", slug: "배추-411", kind: "photo" },
  { category: "🎂 생일 축하", slug: "쑥갓-526", kind: "ai" },
  { category: "🏃 동호회 모임", slug: "당근-445", kind: "photo" },
  { category: "🏃 동호회 모임", slug: "브로콜리-541", kind: "ai" },
  { category: "🍱 소풍/피크닉", slug: "죽순-081", kind: "photo" },
  { category: "🍱 소풍/피크닉", slug: "죽순-830", kind: "ai" },
  { category: "⛺ 캠핑", slug: "양배추-049", kind: "photo" },
  { category: "⛺ 캠핑", slug: "감자-334", kind: "ai" },
  { category: "🥾 등산/트레킹", slug: "도라지-751", kind: "photo" },
  { category: "🥾 등산/트레킹", slug: "대파-159", kind: "ai" },
  { category: "🎬 영화 감상", slug: "새송이버섯-423", kind: "photo" },
  { category: "🎬 영화 감상", slug: "표고-723", kind: "ai" },
  { category: "🎲 보드게임", slug: "팽이버섯-916", kind: "photo" },
  { category: "🎲 보드게임", slug: "양배추-791", kind: "ai" },
  { category: "☕ 브런치/카페", slug: "무-080", kind: "photo" },
  { category: "☕ 브런치/카페", slug: "마늘-637", kind: "ai" },
  { category: "⚽ 운동/스포츠", slug: "쑥갓-634", kind: "photo" },
  { category: "⚽ 운동/스포츠", slug: "콜리플라워-615", kind: "ai" },
  { category: "🎨 전시회/공연", slug: "새송이버섯-481", kind: "photo" },
  { category: "🎨 전시회/공연", slug: "고구마-844", kind: "ai" },
  { category: "🏖️ 당일치기", slug: "숙주-424", kind: "photo" },
  { category: "🏖️ 당일치기", slug: "부지깽이-573", kind: "ai" },
  { category: "🧳 여행", slug: "옥수수-474", kind: "photo" },
  { category: "🧳 여행", slug: "고춧가루-909", kind: "ai" },
  { category: "📚 독서모임", slug: "고구마-893", kind: "photo" },
  { category: "📚 독서모임", slug: "죽순-568", kind: "ai" },
  { category: "💍 결혼식/청첩장", slug: "생강-454", kind: "photo" },
  { category: "💍 결혼식/청첩장", slug: "쪽파-541", kind: "ai" },
  { category: "👶 돌잔치/회혼잔치", slug: "호박-059", kind: "photo" },
  { category: "👶 돌잔치/회혼잔치", slug: "더덕-932", kind: "ai" },
  { category: "🎓 입학/졸업식", slug: "양파-267", kind: "photo" },
  { category: "🎓 입학/졸업식", slug: "밤-700", kind: "ai" },
  { category: "🎊 개업/기념식", slug: "피망-076", kind: "photo" },
  { category: "🎊 개업/기념식", slug: "대파-972", kind: "ai" },
  { category: "💐 기념일 파티", slug: "양파-570", kind: "photo" },
  { category: "💐 기념일 파티", slug: "고추-612", kind: "ai" },
  // AI 실사사진 (seed-ai-photo-samples, imageStyle:"photo")
  { category: "🎄 크리스마스", slug: "새송이버섯-172", kind: "ai-photo" },
  { category: "🍻 팀 회식", slug: "당근-773", kind: "ai-photo" },
  { category: "🥂 연말 파티", slug: "연근-907", kind: "ai-photo" },
  { category: "🎂 생일 축하", slug: "아스파라거스-209", kind: "ai-photo" },
  { category: "🏃 동호회 모임", slug: "도라지-819", kind: "ai-photo" },
  { category: "🍱 소풍/피크닉", slug: "고추-642", kind: "ai-photo" },
  { category: "⛺ 캠핑", slug: "뚝갓-332", kind: "ai-photo" },
  { category: "🥾 등산/트레킹", slug: "표고-182", kind: "ai-photo" },
  { category: "🎬 영화 감상", slug: "당근-325", kind: "ai-photo" },
  { category: "🎲 보드게임", slug: "청경채-783", kind: "ai-photo" },
  { category: "☕ 브런치/카페", slug: "밤-745", kind: "ai-photo" },
  { category: "⚽ 운동/스포츠", slug: "콜리플라워-144", kind: "ai-photo" },
  { category: "🎨 전시회/공연", slug: "양상추-161", kind: "ai-photo" },
  { category: "🏖️ 당일치기", slug: "양송이버섯-672", kind: "ai-photo" },
  { category: "🧳 여행", slug: "우엉-763", kind: "ai-photo" },
  { category: "📚 독서모임", slug: "양상추-800", kind: "ai-photo" },
  { category: "💍 결혼식/청첩장", slug: "피망-757", kind: "ai-photo" },
  { category: "👶 돌잔치/회혼잔치", slug: "새송이버섯-988", kind: "ai-photo" },
  { category: "🎓 입학/졸업식", slug: "양상추-202", kind: "ai-photo" },
  { category: "🎊 개업/기념식", slug: "뚝갓-631", kind: "ai-photo" },
  { category: "💐 기념일 파티", slug: "죽순-385", kind: "ai-photo" },
];

// 카테고리별 샘플 조회 — 홈 갤러리 칩 필터용
export function samplesByCategory(): { category: string; refs: SampleRef[] }[] {
  const cats = [...new Set(SAMPLE_INVITATIONS.map((s) => s.category))];
  return cats.map((category) => ({
    category,
    refs: SAMPLE_INVITATIONS.filter((s) => s.category === category),
  }));
}
