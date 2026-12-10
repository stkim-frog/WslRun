// 홈 화면 "테마별 미리보기" 샘플 초대장 정의 — seed-samples(실사)/seed-ai-samples(AI) 공용.
// create-wizard/AI_CATEGORIES 20종과 동일 순서/이름 유지 필수.
// theme은 AI 일러스트 생성 시 generate-image의 테마 키.
// seed 라우트는 ?categories=이름1|이름2 로 일부 카테고리만 시드 가능.
export interface SampleDef {
  category: string;
  title: string;
  query: string; // Pixabay 영문 검색어
  placeName: string;
  capacity: number;
  greeting: string;
  theme: string; // generate-image THEMES 키
}

export const SAMPLES: SampleDef[] = [
  { category: "🎄 크리스마스", title: "크리스마스 디너 모임", query: "christmas dinner table", placeName: "브런치하우스 압구정", capacity: 12, greeting: "크리스마스가 다가왔어요! 따뜻한 디너와 함께 즐거운 연말을 보내요.", theme: "festive" },
  { category: "🍻 팀 회식", title: "금요일 팀 회식", query: "korean bbq restaurant", placeName: "홍대 푸드트럭 거리", capacity: 15, greeting: "한 주 수고했어요! 맛있는 고기와 시원한 맥주로 회식해요.", theme: "warm" },
  { category: "🥂 연말 파티", title: "연말 송년 파티", query: "new year eve party", placeName: "여의도 루프탑 바", capacity: 30, greeting: "올해도 수고 많으셨어요! 새해를 앞두고 다 같이 떠들어요.", theme: "neon" },
  { category: "🎂 생일 축하", title: "생일 축하 모임", query: "birthday cake candles", placeName: "강남 디저트 카페", capacity: 10, greeting: "생일을 함께 축하해요! 케이크와 선물, 웃음 가득한 시간 보내요.", theme: "cute" },
  { category: "🏃 동호회 모임", title: "주말 러닝 크루", query: "running group park", placeName: "한강공원 여의도", capacity: 20, greeting: "같이 달리면 더 즐거워요! 주말 아침 러닝 함께해요.", theme: "modern" },
  { category: "🍱 소풍/피크닉", title: "가을 소풍 데이", query: "picnic food blanket", placeName: "올림픽공원 나들이터", capacity: 25, greeting: "맛있는 도시락 싸들고 소풍 가요! 날씨 좋을 때 만나요.", theme: "japanese" },
  { category: "⛺ 캠핑", title: "초보 캠핑 함께해요", query: "camping tent night", placeName: "가평 오토캠핑장", capacity: 8, greeting: "처음 캠핑이라도 괜찮아요! 장비 같이 나눠 써요.", theme: "vintage" },
  { category: "🥾 등산/트레킹", title: "주말 등산 모임", query: "hiking mountain trail", placeName: "북한산 백운대", capacity: 15, greeting: "상쾌한 공기 마시며 등산해요! 초보도 환영합니다.", theme: "minimal" },
  { category: "🎬 영화 감상", title: "영화 같이 보기", query: "movie theater seats", placeName: "CGV 용산아이파크몰", capacity: 6, greeting: "좋은 영화와 좋은 사람들! 같이 보고 감상 나눠요.", theme: "pop" },
  { category: "🎲 보드게임", title: "보드게임 카페 모임", query: "board game cafe", placeName: "홍대 보드게임 카페", capacity: 12, greeting: "게임으로 시작되는 즐거운 시간! 룰 설명해드려요.", theme: "clay" },
  { category: "☕ 브런치/카페", title: "주말 브런치 모임", query: "brunch cafe food", placeName: "성수 카페거리", capacity: 8, greeting: "느긋한 주말 아침, 맛있는 브런치 먹으러 만나요.", theme: "dreamy" },
  { category: "⚽ 운동/스포츠", title: "풋살 동호회", query: "soccer game field", placeName: "잠실 풋살장", capacity: 14, greeting: "땀 흘리며 즐기는 풋살! 실력 무관하게 함께해요.", theme: "sketch" },
  { category: "🎨 전시회/공연", title: "전시회 함께 관람", query: "art exhibition gallery", placeName: "서울시립미술관", capacity: 10, greeting: "좋은 전시와 좋은 대화! 함께 관람하고 이야기해요.", theme: "render3d" },
  { category: "🏖️ 당일치기", title: "당일치기 여행", query: "beach sea day", placeName: "강릉 경포대", capacity: 20, greeting: "아침에 출발해 저녁에 돌아오는 당일치기! 가벼운 마음으로.", theme: "papercut" },
  { category: "🧳 여행", title: "제주도 2박 3일 여행", query: "jeju island travel", placeName: "제주 신라호텔", capacity: 4, greeting: "제주에서 만나요! 오름과 바다, 맛있는 음식까지 알찬 여행이에요.", theme: "japanese" },
  { category: "📚 독서모임", title: "독서 모임 3기", query: "books coffee reading", placeName: "을지로 책방골목", capacity: 8, greeting: "같은 책, 다른 이야기! 독후감 나누는 시간이에요.", theme: "webtoon" },
  { category: "💍 결혼식/청첩장", title: "우리 결혼식 피로연", query: "wedding reception hall", placeName: "아이파크몰 다이아몬드홀", capacity: 50, greeting: "저희의 새로운 시작을 함께 축복해 주시면 감사하겠습니다. 소중한 분들을 모시고 싶습니다.", theme: "minimal" },
  { category: "👶 돌잔치/회혼잔치", title: "우리 아기 돌잔치", query: "baby first birthday party", placeName: "신라호텔 연회장", capacity: 20, greeting: "아기의 첫 생일을 가족과 함께 축하하는 자리를 마련했습니다. 건강하게 자라온 우리 아이의 소중한 순간을 함께 나눠주세요.", theme: "cute" },
  { category: "🎓 입학/졸업식", title: "졸업식 축하 모임", query: "graduation ceremony students", placeName: "고려대학교 대운동장", capacity: 30, greeting: "졸업과 입학, 새로운 장을 여는 특별한 날입니다. 축하와 응원을 나눌 수 있도록 함께해 주세요.", theme: "pop" },
  { category: "🎊 개업/기념식", title: "새 가게 개업 축하", query: "grand opening celebration", placeName: "성수동 제과점", capacity: 40, greeting: "새로운 출발을 축하하는 자리를 마련했습니다. 여러분의 성원과 축복이 큰 힘이 되리라 믿습니다.", theme: "modern" },
  { category: "💐 기념일 파티", title: "결혼기념일 디너 파티", query: "anniversary dinner candles", placeName: "한강 뷔페 레스토랑", capacity: 10, greeting: "함께한 세월을 기념하는 특별한 밤입니다. 서로에게 고마웠던 마음을 전하고, 앞으로의 행복을 함께 약속하는 자리에 초대합니다.", theme: "dreamy" },
];
