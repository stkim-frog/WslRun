import type { SupabaseClient } from "@supabase/supabase-js";
import { generateSlugCandidate } from "@/lib/slug";

// 인사 카드(감사·축하·작별 등) — Phase 1은 Supabase Storage JSON 인덱스 방식.
// invitation 테이블과 분리된 독립 기능 (RSVP/정원 없음).
// 추후 전용 테이블 마이그레이션 시 이 모듈만 교체하면 된다.

export type CardKind = "thanks" | "celebrate" | "farewell" | "again";

export const CARD_KINDS: { id: CardKind; label: string; emoji: string; hint: string }[] = [
  { id: "thanks", label: "감사 인사", emoji: "💐", hint: "도움을 주신 분께 고마움을 전해요" },
  { id: "celebrate", label: "축하", emoji: "🎉", hint: "합격·승진·결혼 등 기쁜 소식을 축하해요" },
  { id: "farewell", label: "작별 인사", emoji: "💌", hint: "떠나는 분께 아쉬움과 감사를 전해요" },
  { id: "again", label: "다시 만나요", emoji: "👋", hint: "헤어졌다가 다시 만날 때 인사를 나눠요" },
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
