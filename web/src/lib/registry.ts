// 폐쇄형 목록 — 기기 로컬 레지스트리 (REQ-035 ②)
// "내가 만든/받은" 초대장만 기록. 서버에는 아무것도 안 올라감.
// - received: 링크 열람 즉시 자동 저장 (개별 숨기기 가능)
// - made: 초대장 생성/관리자 진입 시 기록
const REGISTRY_KEY = "wslrun_registry";
const MAX_ENTRIES = 100;

export interface RegistryEntry {
  ref: string; // slug 우선, 없으면 uuid
  title: string;
  role: "made" | "received";
  at: number; // epoch ms
  hidden?: boolean; // 목록에서 숨김 — 복원 가능
}

export function getRegistry(): RegistryEntry[] {
  try {
    const raw = window.localStorage.getItem(REGISTRY_KEY);
    if (!raw) return [];
    const list = JSON.parse(raw) as RegistryEntry[];
    return Array.isArray(list) ? list : [];
  } catch {
    return [];
  }
}

function save(entries: RegistryEntry[]) {
  window.localStorage.setItem(REGISTRY_KEY, JSON.stringify(entries));
}

// 링크 열람/생성 시 기록 — 같은 ref는 role 승격(made>received) + 최신순
export function recordVisit(
  ref: string,
  title: string,
  role: "made" | "received",
) {
  if (!ref) return;
  const list = getRegistry().filter((e) => e.ref !== ref);
  const prev = getRegistry().find((e) => e.ref === ref);
  const effectiveRole =
    role === "made" || prev?.role === "made" ? "made" : "received";
  list.unshift({ ref, title, role: effectiveRole, at: Date.now() });
  save(list.slice(0, MAX_ENTRIES));
}

// 보관함에서 개별 숨기기/복원 — 서버 데이터는 건드리지 않음
// 숨김은 soft-delete: 항목을 지우지 않고 hidden 플래그만 설정해 복원 가능
export function setRegistryHidden(ref: string, hidden: boolean) {
  save(
    getRegistry().map((e) =>
      e.ref === ref ? { ...e, hidden: hidden || undefined } : e,
    ),
  );
}

// 레지스트리에서 완전 삭제 — 서버 삭제 항목 정리용
export function removeRegistryEntry(ref: string) {
  save(getRegistry().filter((e) => e.ref !== ref));
}
