/// 모임 카테고리 공용 카탈로그 — web/src/lib/ai-styles.ts와 동일 규칙 유지.
///
/// 기본 순서: 상시 수요 높은 순 → 취미/활동 → 격식/가족 행사 →
/// 시즌 한정(크리스마스/연말파티).
/// 월별 부스트(MONTH_BOOST)로 해당 월 관련 카테고리를 앞쪽으로 끌어올린다.
library;

const kAiCategories = <String>[
  '🎂 생일 축하', '🍻 팀 회식', '💐 기념일 파티', '🏃 동호회 모임',
  '☕ 브런치/카페', '🎲 보드게임', '🍱 소풍/피크닉', '⛺ 캠핑',
  '🥾 등산/트레킹', '🎬 영화 감상', '⚽ 운동/스포츠', '🎨 전시회/공연',
  '🏖️ 당일치기', '🧳 여행', '📚 독서모임',
  '💍 결혼식/청첩장', '👶 돌잔치/회혼잔치', '🎓 입학/졸업식', '🎊 개업/기념식',
  '🎄 크리스마스', '🥂 연말 파티',
];

/// 월별 카테고리 부스트 (1~12) — 한국 주요 행사/시즌 기준
const _monthBoost = <int, List<String>>{
  1: ['🥂 연말 파티'],
  2: ['💐 기념일 파티', '🎓 입학/졸업식'],
  3: ['🎓 입학/졸업식', '🍱 소풍/피크닉'],
  4: ['🍱 소풍/피크닉', '⛺ 캠핑'],
  5: ['👶 돌잔치/회혼잔치', '🎂 생일 축하'],
  6: ['🏃 동호회 모임', '⚽ 운동/스포츠'],
  7: ['🏖️ 당일치기', '⛺ 캠핑', '🧳 여행'],
  8: ['⛺ 캠핑', '🏖️ 당일치기', '🧳 여행'],
  9: ['🥾 등산/트레킹', '🎬 영화 감상'],
  10: ['🥾 등산/트레킹', '🎨 전시회/공연'],
  11: ['🎄 크리스마스', '🥂 연말 파티', '🎂 생일 축하'],
  12: ['🎄 크리스마스', '🥂 연말 파티'],
};

/// 월별 부스트를 반영한 카테고리 순서
List<String> orderedCategories([DateTime? now]) {
  final month = (now ?? DateTime.now()).month;
  final boost = (_monthBoost[month] ?? const <String>[])
      .where(kAiCategories.contains)
      .toList();
  return [
    ...boost,
    ...kAiCategories.where((c) => !boost.contains(c)),
  ];
}

/// 예시 문구 선두 토큰(이모지) → 해당 카테고리의 월별 정렬 순위 (없으면 끝)
int exampleRank(String example, [DateTime? now]) {
  final token = example.split(' ').first;
  final idx = orderedCategories(now).indexWhere((c) => c.startsWith(token));
  return idx == -1 ? 1 << 30 : idx;
}

/// 예시 목록을 카테고리 월별 순서로 정렬 (안정 정렬)
List<String> orderedExamples(List<String> examples, [DateTime? now]) {
  final indexed = examples.asMap().entries.toList()
    ..sort((a, b) {
      final r = exampleRank(a.value, now) - exampleRank(b.value, now);
      return r != 0 ? r : a.key - b.key;
    });
  return indexed.map((e) => e.value).toList();
}

/// 카테고리 → 이모지/기호 접두 제거 키 ('💍 결혼식/청첩장' → '결혼식/청첩장')
String categoryKey(String category) =>
    category.replaceFirst(RegExp(r'^[^\w가-힣]+'), '');
