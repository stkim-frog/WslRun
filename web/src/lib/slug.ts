import type { SupabaseClient } from "@supabase/supabase-js";
import type { Invitation } from "./supabase";

// 채소명 + 3자리 숫자 형태의 공개용 초대장 코드 (예: 감자-042)
const VEGETABLES = [
  "감자", "당근", "양파", "마늘", "배추", "무", "고추", "피망",
  "애호박", "호박", "오이", "가지", "양배추", "브로콜리", "콜리플라워",
  "상추", "깻잎", "시금치", "고사리", "죽순", "연근", "우엉", "도라지",
  "숙주", "부지깽이", "쑥갓", "청경채", "양상추", "아스파라거스", "옥수수",
  "고구마", "밤", "더덕", "마늘쫑", "쪽파", "대파", "생강", "고춧가루",
  "느타리", "표고", "팽이버섯", "양송이버섯", "새송이버섯",
];

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function generateSlugCandidate(): string {
  const veg = VEGETABLES[Math.floor(Math.random() * VEGETABLES.length)];
  const num = String(Math.floor(Math.random() * 1000)).padStart(3, "0");
  return `${veg}-${num}`;
}

// slug 중복 검사 후 사용 가능한 후보 반환 (unique index가 최종 보장)
export async function createUniqueSlug(
  supabase: SupabaseClient,
): Promise<string> {
  for (let i = 0; i < 10; i++) {
    const candidate = generateSlugCandidate();
    const { data } = await supabase
      .from("invitation")
      .select("id")
      .eq("slug", candidate)
      .maybeSingle();
    if (!data) return candidate;
  }
  // 극히 드문 경우 — 숫자 범위를 넓혀 재시도
  return `${VEGETABLES[Math.floor(Math.random() * VEGETABLES.length)]}-${Math.floor(Math.random() * 100000)}`;
}

// URL/입력값이 UUID면 id로, 아니면 slug로 조회
export async function findInvitationByRef(
  supabase: SupabaseClient,
  ref: string,
): Promise<Invitation | null> {
  // Next.js 16은 dynamic param을 디코딩하지 않고 전달할 수 있음
  const key = decodeURIComponent(ref);
  const { data } = await supabase
    .from("invitation")
    .select("*")
    .eq(UUID_RE.test(key) ? "id" : "slug", key)
    .maybeSingle();
  return (data as Invitation | null) ?? null;
}
