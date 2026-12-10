/// 홈 화면 "테마별 미리보기" 샘플 초대장 매핑.
/// web/src/lib/samples.ts와 동기화 — /api/seed-samples(Pixabay 실사) +
/// /api/seed-ai-samples(AI 일러스트)가 생성한 invitation.slug.
/// kind: "photo"=Pixabay 실사, "ai"=AI 일러스트, "ai-photo"=AI 실사사진
class SampleRef {
  const SampleRef(this.category, this.slug, this.kind);

  final String category;
  final String slug;
  final String kind; // 'photo' | 'ai' | 'ai-photo'
}

const kSampleInvitations = <SampleRef>[
  SampleRef('🎄 크리스마스', '오이-910', 'photo'),
  SampleRef('🎄 크리스마스', '연근-483', 'ai'),
  SampleRef('🍻 팀 회식', '가지-037', 'photo'),
  SampleRef('🍻 팀 회식', '양배추-825', 'ai'),
  SampleRef('🥂 연말 파티', '콜리플라워-737', 'photo'),
  SampleRef('🥂 연말 파티', '깻잎-749', 'ai'),
  SampleRef('🎂 생일 축하', '배추-411', 'photo'),
  SampleRef('🎂 생일 축하', '쑥갓-526', 'ai'),
  SampleRef('🏃 동호회 모임', '당근-445', 'photo'),
  SampleRef('🏃 동호회 모임', '브로콜리-541', 'ai'),
  SampleRef('🍱 소풍/피크닉', '죽순-081', 'photo'),
  SampleRef('🍱 소풍/피크닉', '죽순-830', 'ai'),
  SampleRef('⛺ 캠핑', '양배추-049', 'photo'),
  SampleRef('⛺ 캠핑', '감자-334', 'ai'),
  SampleRef('🥾 등산/트레킹', '도라지-751', 'photo'),
  SampleRef('🥾 등산/트레킹', '대파-159', 'ai'),
  SampleRef('🎬 영화 감상', '새송이버섯-423', 'photo'),
  SampleRef('🎬 영화 감상', '표고-723', 'ai'),
  SampleRef('🎲 보드게임', '팽이버섯-916', 'photo'),
  SampleRef('🎲 보드게임', '양배추-791', 'ai'),
  SampleRef('☕ 브런치/카페', '무-080', 'photo'),
  SampleRef('☕ 브런치/카페', '마늘-637', 'ai'),
  SampleRef('⚽ 운동/스포츠', '쑥갓-634', 'photo'),
  SampleRef('⚽ 운동/스포츠', '콜리플라워-615', 'ai'),
  SampleRef('🎨 전시회/공연', '새송이버섯-481', 'photo'),
  SampleRef('🎨 전시회/공연', '고구마-844', 'ai'),
  SampleRef('🏖️ 당일치기', '숙주-424', 'photo'),
  SampleRef('🏖️ 당일치기', '부지깽이-573', 'ai'),
  SampleRef('🧳 여행', '옥수수-474', 'photo'),
  SampleRef('🧳 여행', '고춧가루-909', 'ai'),
  SampleRef('📚 독서모임', '고구마-893', 'photo'),
  SampleRef('📚 독서모임', '죽순-568', 'ai'),
  SampleRef('💍 결혼식/청첩장', '생강-454', 'photo'),
  SampleRef('💍 결혼식/청첩장', '쪽파-541', 'ai'),
  SampleRef('👶 돌잔치/회혼잔치', '호박-059', 'photo'),
  SampleRef('👶 돌잔치/회혼잔치', '더덕-932', 'ai'),
  SampleRef('🎓 입학/졸업식', '양파-267', 'photo'),
  SampleRef('🎓 입학/졸업식', '밤-700', 'ai'),
  SampleRef('🎊 개업/기념식', '피망-076', 'photo'),
  SampleRef('🎊 개업/기념식', '대파-972', 'ai'),
  SampleRef('💐 기념일 파티', '양파-570', 'photo'),
  SampleRef('💐 기념일 파티', '고추-612', 'ai'),
  // AI 실사사진 (seed-ai-photo-samples, imageStyle:"photo")
  SampleRef('🎄 크리스마스', '새송이버섯-172', 'ai-photo'),
  SampleRef('🍻 팀 회식', '당근-773', 'ai-photo'),
  SampleRef('🥂 연말 파티', '연근-907', 'ai-photo'),
  SampleRef('🎂 생일 축하', '아스파라거스-209', 'ai-photo'),
  SampleRef('🏃 동호회 모임', '도라지-819', 'ai-photo'),
  SampleRef('🍱 소풍/피크닉', '고추-642', 'ai-photo'),
  SampleRef('⛺ 캠핑', '뚝갓-332', 'ai-photo'),
  SampleRef('🥾 등산/트레킹', '표고-182', 'ai-photo'),
  SampleRef('🎬 영화 감상', '당근-325', 'ai-photo'),
  SampleRef('🎲 보드게임', '청경채-783', 'ai-photo'),
  SampleRef('☕ 브런치/카페', '밤-745', 'ai-photo'),
  SampleRef('⚽ 운동/스포츠', '콜리플라워-144', 'ai-photo'),
  SampleRef('🎨 전시회/공연', '양상추-161', 'ai-photo'),
  SampleRef('🏖️ 당일치기', '양송이버섯-672', 'ai-photo'),
  SampleRef('🧳 여행', '우엉-763', 'ai-photo'),
  SampleRef('📚 독서모임', '양상추-800', 'ai-photo'),
  SampleRef('💍 결혼식/청첩장', '피망-757', 'ai-photo'),
  SampleRef('👶 돌잔치/회혼잔치', '새송이버섯-988', 'ai-photo'),
  SampleRef('🎓 입학/졸업식', '양상추-202', 'ai-photo'),
  SampleRef('🎊 개업/기념식', '뚝갓-631', 'ai-photo'),
  SampleRef('💐 기념일 파티', '죽순-385', 'ai-photo'),
];

/// 카테고리별 샘플 그룹 — 칩 필터용 (web samplesByCategory 대응)
List<({String category, List<SampleRef> refs})> samplesByCategory() {
  final cats = <String>[];
  for (final s in kSampleInvitations) {
    if (!cats.contains(s.category)) cats.add(s.category);
  }
  return [
    for (final c in cats)
      (
        category: c,
        refs: kSampleInvitations.where((s) => s.category == c).toList(),
      ),
  ];
}
