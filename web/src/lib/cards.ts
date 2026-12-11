import type { SupabaseClient } from "@supabase/supabase-js";
import { generateSlugCandidate } from "@/lib/slug";

// 인사 카드(감사·축하·작별 등) — Phase 1은 Supabase Storage JSON 인덱스 방식.
// invitation 테이블과 분리된 독립 기능 (RSVP/정원 없음).
// 추후 전용 테이블 마이그레이션 시 이 모듈만 교체하면 된다.

export type CardKind =
  | "thanks"
  | "celebrate"
  | "farewell"
  | "again"
  | "birthday"
  | "holiday"
  | "love"
  | "gift"
  | "sorry"
  | "getwell"
  | "wedding"
  | "grad";

export const CARD_KINDS: {
  id: CardKind;
  label: string;
  emoji: string;
  hint: string;
  mood: string;
}[] = [
  { id: "thanks", label: "감사 인사", emoji: "💐", hint: "도움을 주신 분께 고마움을 전해요", mood: "진심 어린 감사와 존경의 분위기" },
  { id: "celebrate", label: "축하", emoji: "🎉", hint: "합격·승진 등 기쁜 소식을 축하해요", mood: "밝고 축하하는 분위기" },
  { id: "farewell", label: "작별 인사", emoji: "💌", hint: "떠나는 분께 아쉬움과 감사를 전해요", mood: "아쉽지만 따뜻하게 응원하는 이별의 분위기" },
  { id: "again", label: "다시 만나요", emoji: "👋", hint: "헤어졌다가 다시 만날 때 인사를 나눠요", mood: "반갑고 기대감 있는 재회의 분위기" },
  { id: "birthday", label: "생일", emoji: "🎂", hint: "생일을 맞은 분께 축하와 소원을 전해요", mood: "생일을 축하하고 따뜻한 소원을 담은 분위기" },
  { id: "holiday", label: "명절", emoji: "🧧", hint: "추석·설날 등 명절 덕담을 전해요", mood: "명절의 정과 덕담을 나누는 정겹고 따뜻한 분위기" },
  { id: "love", label: "사랑해요", emoji: "💕", hint: "좋아하는 사람에게 마음을 전해요", mood: "진심 어린 애정과 고백의 분위기" },
  { id: "gift", label: "선물", emoji: "🎁", hint: "선물을 받은 분께 감사와 기쁨을 전해요", mood: "고마움과 기쁨을 나누는 따뜻한 분위기" },
  { id: "sorry", label: "사과", emoji: "🙇", hint: "잘못한 일을 진심으로 사과해요", mood: "진심 어린 뉘우침과 사과의 분위기" },
  { id: "getwell", label: "쾌유·응원", emoji: "🌷", hint: "아픈 분께 쾌유와 응원을 전해요", mood: "빠른 쾌유와 따뜻한 응원의 분위기" },
  { id: "wedding", label: "결혼", emoji: "💍", hint: "결혼하는 분께 축하와 덕담을 전해요", mood: "결혼을 축하하고 덕담을 전하는 축하의 분위기" },
  { id: "grad", label: "입학·졸업", emoji: "🎓", hint: "입학·졸업을 축하하고 격려해요", mood: "입학·졸업을 축하하고 격려하는 밝은 분위기" },
];

export function cardKindLabel(kind: string): string {
  return CARD_KINDS.find((k) => k.id === kind)?.label ?? kind;
}

export function cardKindEmoji(kind: string): string {
  return CARD_KINDS.find((k) => k.id === kind)?.emoji ?? "💌";
}

export interface CardRecord {
  slug: string;
  kind: CardKind;
  recipient: string | null;
  message: string;
  sender: string | null;
  image_url: string | null;
  theme: string | null;
  image_style: string | null;
  created: number;
  share_count: number;
}

const BUCKET = "api-usage";
const INDEX_PATH = "cards-index.json";

type Index = Record<string, CardRecord>;

export async function loadCardIndex(
  supabase: SupabaseClient,
): Promise<Index> {
  try {
    const { data, error } = await supabase.storage
      .from(BUCKET)
      .download(INDEX_PATH);
    if (error || !data) return {};
    const parsed = JSON.parse(await data.text());
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}

async function saveCardIndex(
  supabase: SupabaseClient,
  index: Index,
): Promise<boolean> {
  const { error } = await supabase.storage
    .from(BUCKET)
    .upload(INDEX_PATH, JSON.stringify(index), {
      contentType: "application/json",
      upsert: true,
    });
  return !error;
}

export async function getCard(
  supabase: SupabaseClient,
  slug: string,
): Promise<CardRecord | null> {
  const index = await loadCardIndex(supabase);
  return index[slug] ?? null;
}

// slug 중복 없이 카드 레코드 추가 — 생성 후 레코드 반환
export async function createCardRecord(
  supabase: SupabaseClient,
  input: Omit<CardRecord, "slug" | "created" | "share_count">,
): Promise<CardRecord | null> {
  const index = await loadCardIndex(supabase);
  for (let i = 0; i < 10; i++) {
    const slug = generateSlugCandidate();
    if (index[slug]) continue;
    const record: CardRecord = {
      ...input,
      slug,
      created: Date.now(),
      share_count: 0,
    };
    index[slug] = record;
    if (await saveCardIndex(supabase, index)) return record;
    return null;
  }
  return null;
}

export async function bumpCardShareCount(
  supabase: SupabaseClient,
  slug: string,
): Promise<void> {
  const index = await loadCardIndex(supabase);
  const rec = index[slug];
  if (!rec) return;
  rec.share_count = (rec.share_count ?? 0) + 1;
  await saveCardIndex(supabase, index);
}
