// 초대장 배경음악(BGM) 카탈로그 — Cloudflare R2 `wslrun-images/bgm/`의 mp3.
// Pixabay Content License + Mixkit Free License 음원 (출처 표기 불필요,
// 상업적 사용 가능). app/lib/bgm.dart와 동일한 트랙 id/라벨을 유지해야 한다.
// invitation.bgm 컬럼에는 track id가 저장되고, 재생 시 이 매핑으로 URL을 해석한다.

export interface BgmTrack {
  id: string;
  label: string;
  // 장르 — BGM_GENRES의 id. 드롭다운/앱 목록을 장르별로 그룹핑
  genre: string;
}

// 장르 정의 — 순서가 UI 표시 순서
export const BGM_GENRES: { id: string; label: string }[] = [
  { id: "acoustic", label: "잔잔한 어쿠스틱" },
  { id: "pop", label: "경쾌한 팝/비트" },
  { id: "jazz", label: "재즈/라운지" },
  { id: "nature", label: "자연/앰비언트" },
  { id: "emotional", label: "감성/오케스트라" },
  { id: "kids", label: "어린이/파티" },
  { id: "special", label: "생일/이벤트" },
  { id: "lofi", label: "로파이/칩텝" },
  { id: "classical", label: "클래식" },
  { id: "rock", label: "록/밴드" },
  { id: "latin", label: "라틴/살사" },
  { id: "cinematic", label: "시네마틱" },
  { id: "spa", label: "명상/스파" },
  { id: "holiday", label: "크리스마스/홀리데이" },
  { id: "wedding", label: "웨딩/로맨스" },
];

export const BGM_TRACKS: BgmTrack[] = [
  // 잔잔한 어쿠스틱
  { id: "acoustic-background", label: "잔잔한 어쿠스틱", genre: "acoustic" },
  { id: "garden-party", label: "가든 파티", genre: "acoustic" },
  { id: "acoustic-guitar", label: "어쿠스틱 기타", genre: "acoustic" },
  // 경쾌한 팝/비트
  { id: "upbeat-corporate", label: "경쾌한 팝", genre: "pop" },
  { id: "upbeat-music", label: "신나는 비트", genre: "pop" },
  { id: "dance-with-me", label: "함께 춤춰요", genre: "pop" },
  { id: "pop-mix", label: "팝 믹스", genre: "pop" },
  { id: "party-music", label: "파티 믹스", genre: "pop" },
  { id: "party-music-2", label: "파티 업템포", genre: "pop" },
  { id: "club-party", label: "클럽 파티", genre: "pop" },
  { id: "dance-music", label: "댄스 비트", genre: "pop" },
  { id: "business-event", label: "비즈니스 이벤트", genre: "pop" },
  { id: "festival-dance", label: "페스티벌 댄스", genre: "pop" },
  { id: "sport-beat", label: "스포츠 비트", genre: "pop" },
  { id: "sport-music", label: "스포츠 믹스", genre: "pop" },
  // 재즈/라운지
  { id: "jazz-club", label: "한잔의 재즈", genre: "jazz" },
  { id: "exhibition", label: "전시회 산책", genre: "jazz" },
  { id: "ask-the-question", label: "느린 재즈", genre: "jazz" },
  { id: "jazz-restaurant", label: "재즈 레스토랑", genre: "jazz" },
  { id: "night-piano", label: "나이트 피아노", genre: "jazz" },
  { id: "excursion-nights", label: "익스커션 나이트", genre: "jazz" },
  // 자연/앰비언트
  { id: "melody-of-nature", label: "맑은 자연의 멜로디", genre: "nature" },
  { id: "rain-desert-sky", label: "사막의 비", genre: "nature" },
  { id: "nature-ambient", label: "자연의 숨결", genre: "nature" },
  // 감성/오케스트라
  { id: "violins-in-the-mist", label: "감성적인 바이올린", genre: "emotional" },
  { id: "celtic-violin", label: "켈틱 바이올린", genre: "emotional" },
  { id: "autumn-violin", label: "가을의 바이올린", genre: "emotional" },
  // 어린이/파티
  { id: "family-picnic", label: "가족 소풍", genre: "kids" },
  { id: "carnival-joy", label: "카니발 조이", genre: "kids" },
  { id: "smile-booth", label: "스마일 부스", genre: "kids" },
  // 생일/이벤트
  { id: "happy-birthday", label: "생일 축하", genre: "special" },
  { id: "birthday-tune", label: "생일 팡파레", genre: "special" },
  { id: "halloween-party", label: "할로윈 파티", genre: "special" },
  // 로파이/칩텝
  { id: "work-study", label: "공부/작업 믹스", genre: "lofi" },
  { id: "lofi-study", label: "로파이 스터디", genre: "lofi" },
  { id: "silent-night-lights", label: "사일런트 나이트", genre: "lofi" },
  // 클래식
  { id: "eternal-classic", label: "이터널 클래식", genre: "classical" },
  { id: "my-classic", label: "마이 클래식", genre: "classical" },
  { id: "classic-piano", label: "클래식 피아노", genre: "classical" },
  // 록/밴드
  { id: "new-year-rock", label: "새해 인디 록", genre: "rock" },
  { id: "sport-rock-trailer", label: "스포츠 록", genre: "rock" },
  { id: "dirty-rock", label: "더티 록", genre: "rock" },
  // 라틴/살사
  { id: "afrobeats-party", label: "아프로비트 파티", genre: "latin" },
  // 시네마틱
  { id: "promo-teaser", label: "프로모 티저", genre: "cinematic" },
  { id: "safe-trip", label: "세이프 트립", genre: "cinematic" },
  // 명상/스파
  { id: "binaural-nature", label: "바이노럴 네이처", genre: "spa" },
  // 크리스마스/홀리데이
  { id: "christmas-event", label: "크리스마스 이벤트", genre: "holiday" },
  { id: "happy-new-year", label: "해피 뉴 이어", genre: "holiday" },
  // 웨딩/로맨스
  { id: "wedding", label: "웨딩", genre: "wedding" },
  { id: "wedding-2", label: "웨딩 모던", genre: "wedding" },
  { id: "beautiful-wedding", label: "아름다운 웨딩", genre: "wedding" },
  // ── 추가 샘플 (Mixkit Free License) ──
  { id: "serene-view", label: "세련된 풍경", genre: "acoustic" },
  { id: "secret-garden", label: "비밀의 정원", genre: "acoustic" },
  { id: "beautiful-dream", label: "아름다운 꿈", genre: "emotional" },
  { id: "sun-and-his-daughter", label: "태양과 딸", genre: "emotional" },
  { id: "valley-sunset", label: "계곡의 석양", genre: "cinematic" },
  { id: "spirit-in-the-woods", label: "숲속의 숨결", genre: "nature" },
  { id: "forest-treasure", label: "숲의 보물", genre: "nature" },
  { id: "wedding-01", label: "웨딩 01", genre: "wedding" },
  { id: "romantic", label: "로맨틱", genre: "wedding" },
  { id: "gimme-that-groove", label: "그루브", genre: "pop" },
  { id: "pop-05", label: "팝 05", genre: "pop" },
  { id: "games-worldbeat", label: "게임 월드비트", genre: "kids" },
  { id: "a-very-happy-christmas", label: "메리 크리스마스", genre: "holiday" },
  { id: "sleepy-cat", label: "슬리피 캣", genre: "lofi" },
  { id: "latin-lovers", label: "라틴 러버스", genre: "latin" },
  { id: "island-beat", label: "아일랜드 비트", genre: "latin" },
];

// 장르별 그룹핑 — BGM_GENRES 순서 유지, 트랙은 카탈로그 순서 유지
export function bgmTracksByGenre(): { genre: string; label: string; tracks: BgmTrack[] }[] {
  return BGM_GENRES.map((g) => ({
    genre: g.id,
    label: g.label,
    tracks: BGM_TRACKS.filter((t) => t.genre === g.id),
  })).filter((g) => g.tracks.length > 0);
}

// R2 공개 URL base — src/lib/r2.ts의 R2_PUBLIC_BASE와 동일 값 (공개 정보)
const R2_PUBLIC_BASE = "https://img.thinkthenrun.com";

export function bgmUrl(id: string | null | undefined): string | null {
  if (!id || !BGM_TRACKS.some((t) => t.id === id)) return null;
  return `${R2_PUBLIC_BASE}/bgm/${id}.mp3`;
}

// 장르별 분위기 키워드 — 카테고리/인사말 키워드와 매칭해 장르를 추천하고,
// 해당 장르의 트랙 중 하나를 랜덤으로 고른다 (같은 조건이어도 곡이 매번 달라짐).
const BGM_SUGGEST_KEYWORDS: Record<string, string[]> = {
  special: ["생일", "birthday", "돌잔치", "환갑", "회혼", "할로윈", "halloween", "기념일", "개업", "입학", "졸업", "기념식"],
  holiday: ["크리스마스", "christmas", "연말", "송년회", "새해", "new year"],
  wedding: ["결혼", "웨딩", "청첩", "예식", "프로포즈", "발렌타인", "로맨틱", "커플", "데이트"],
  jazz: ["회식", "술", "카페", "브런치", "와인", "술집", "이자카야", "전시", "공연", "갤러리", "미술관"],
  pop: ["스포츠", "운동", "축구", "농구", "동호회", "러닝", "마라톤", "파티", "동창회", "페스티벌", "축제"],
  acoustic: ["독서", "소규모", "모임", "차", "티타임", "아침"],
  kids: ["소풍", "피크닉", "가족", "어린이", "보드게임", "캠핑", "나들이", "아이"],
  nature: ["캠핑", "등산", "트레킹", "자연", "한강", "드라이브", "야외"],
  emotional: ["감성", "잔잔", "아련", "슬픔", "이별"],
  lofi: ["공부", "작업", "늦은밤", "새벽", "야간", "homework", "study", "lofi"],
  classical: ["클래식", "피아노", "오케스트라", "연주회", "격식"],
  rock: ["록", "밴드", "콘서트", "라이브"],
  latin: ["라틴", "살사", "레게톤", "댄스", "춤"],
  cinematic: ["시네마", "영상", "예고편", "여행", "브이로그"],
  spa: ["요가", "명상", "힐링", "스파", "웰니스", "릴렉스"],
};

// 카테고리+키워드 텍스트에서 가장 어울리는 BGM 장르를 찾고,
// 그 장르의 트랙 중 하나를 랜덤으로 반환한다 (항상 SOMETHING 선택).
export function suggestBgm(context: string): string {
  const text = context.toLowerCase();
  let bestGenre = "";
  let bestScore = 0;
  for (const [genre, kws] of Object.entries(BGM_SUGGEST_KEYWORDS)) {
    const score = kws.reduce((s, k) => s + (text.includes(k) ? 1 : 0), 0);
    if (score > bestScore) {
      bestScore = score;
      bestGenre = genre;
    }
  }
  const pool = BGM_TRACKS.filter((t) => t.genre === (bestGenre || "acoustic"));
  const pick = pool.length > 0 ? pool : BGM_TRACKS;
  return pick[Math.floor(Math.random() * pick.length)]?.id ?? "acoustic-background";
}
