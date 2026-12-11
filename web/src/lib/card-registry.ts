// 인사 카드 — 기기 로컬 레지스트리 (registry.ts와 동일 패턴)
// "내가 만든/받은" 카드만 기록. 서버에는 아무것도 안 올라감.
// - received: /c/<slug> 카드 페이지 열람 시 자동 저장
// - made: 카드 생성 시 기록
const CARD_REGISTRY_KEY = "wslrun_card_registry";
const MAX_ENTRIES = 100;

export interface CardRegistryEntry {
  ref: string; // card slug
  title: string; // 카드 종류 라벨 등 표시용
  role: "made" | "received";
  at: number; // epoch ms
  hidden?: boolean;
}

export function getCardRegistry(): CardRegistryEntry[] {
  try {
    const raw = window.localStorage.getItem(CARD_REGISTRY_KEY);
    if (!raw) return [];
    const list = JSON.parse(raw) as CardRegistryEntry[];
    return Array.isArray(list) ? list : [];
  } catch {
    return [];
  }
}

function save(entries: CardRegistryEntry[]) {
  window.localStorage.setItem(CARD_REGISTRY_KEY, JSON.stringify(entries));
}

// 카드 열람/생성 시 기록 — 같은 slug는 role 승격(made>received) + 최신순
export function recordCardVisit(
  ref: string,
  title: string,
  role: "made" | "received",
) {
  if (!ref) return;
  const list = getCardRegistry().filter((e) => e.ref !== ref);
  const prev = getCardRegistry().find((e) => e.ref === ref);
  const effectiveRole =
    role === "made" || prev?.role === "made" ? "made" : "received";
  list.unshift({ ref, title, role: effectiveRole, at: Date.now() });
  save(list.slice(0, MAX_ENTRIES));
}

export function setCardRegistryHidden(ref: string, hidden: boolean) {
  save(
    getCardRegistry().map((e) =>
      e.ref === ref ? { ...e, hidden: hidden || undefined } : e,
    ),
  );
}

export function removeCardRegistryEntry(ref: string) {
  save(getCardRegistry().filter((e) => e.ref !== ref));
}
