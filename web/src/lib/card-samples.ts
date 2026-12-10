// 홈 화면 인사 카드 샘플 — /api/cards로 생성된 샘플 카드 슬러그.
// web/src/app/c/[slug] 뷰로 연결되는 실제 카드 레코드.
export interface CardSample {
  slug: string;
  label: string;
  emoji: string;
  image: string | null;
}

export const CARD_SAMPLES: CardSample[] = [
  {
    slug: "연근-960",
    label: "감사 인사",
    emoji: "💐",
    image: "https://img.thinkthenrun.com/ai/7e712018-458c-4e51-8a49-86848cb9bfd7.jpg",
  },
  {
    slug: "마늘쫑-878",
    label: "축하",
    emoji: "🎉",
    image: "https://img.thinkthenrun.com/ai/075681b2-0e46-4d5a-8fa4-7baadd0fdd18.jpg",
  },
  {
    slug: "숙주-201",
    label: "작별 인사",
    emoji: "💌",
    image: "https://img.thinkthenrun.com/ai/b6c74b83-796a-48ac-8403-314e0872b41c.jpg",
  },
];
