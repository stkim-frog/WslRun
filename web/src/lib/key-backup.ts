// 키 백업/내보내기 — Phase 1 필수 (REQ-035 ⑩)
// 이 기기의 모든 암호화 키·관리 토큰·레지스트리를 JSON 파일로 다운로드.
// 복구(가져오기)는 Phase 2 기기키 기능에서 제공 예정.

export interface KeyBackup {
  format: "ansim-key-backup";
  version: 1;
  exportedAt: string;
  imageKeys: Record<string, string>;
  responseKeys: Record<string, unknown>;
  respondentKeys: Record<string, string>;
  adminTokens: Record<string, string>;
  masterKey: string | null;
  registry: unknown[];
}

const IMG_PREFIX = "wslrun:imgkey:";
const RESP_PREFIX = "wslrun:respkey:";
const RESPONDENT_PREFIX = "wslrun:respondent:";
const ADMIN_PREFIX = "wslrun_admin:";
const MASTER_KEY = "wslrun_admin_master";
const REGISTRY_KEY = "wslrun_registry";

export function collectKeyBackup(): KeyBackup {
  const imageKeys: Record<string, string> = {};
  const responseKeys: Record<string, unknown> = {};
  const respondentKeys: Record<string, string> = {};
  const adminTokens: Record<string, string> = {};
  let masterKey: string | null = null;
  let registry: unknown[] = [];

  for (let i = 0; i < window.localStorage.length; i++) {
    const k = window.localStorage.key(i);
    if (!k) continue;
    const v = window.localStorage.getItem(k);
    if (v == null) continue;
    if (k.startsWith(IMG_PREFIX)) {
      imageKeys[k.slice(IMG_PREFIX.length)] = v;
    } else if (k.startsWith(RESP_PREFIX)) {
      const ref = k.slice(RESP_PREFIX.length);
      try {
        responseKeys[ref] = JSON.parse(v);
      } catch {
        responseKeys[ref] = v;
      }
    } else if (k.startsWith(RESPONDENT_PREFIX)) {
      respondentKeys[k.slice(RESPONDENT_PREFIX.length)] = v;
    } else if (k.startsWith(ADMIN_PREFIX)) {
      adminTokens[k.slice(ADMIN_PREFIX.length)] = v;
    } else if (k === MASTER_KEY) {
      masterKey = v;
    } else if (k === REGISTRY_KEY) {
      try {
        const parsed = JSON.parse(v);
        if (Array.isArray(parsed)) registry = parsed;
      } catch {
        // 레지스트리 파싱 실패 시 빈 배열 유지
      }
    }
  }

  return {
    format: "ansim-key-backup",
    version: 1,
    exportedAt: new Date().toISOString(),
    imageKeys,
    responseKeys,
    respondentKeys,
    adminTokens,
    masterKey,
    registry,
  };
}

export function downloadKeyBackup(): number {
  const backup = collectKeyBackup();
  const total =
    Object.keys(backup.imageKeys).length +
    Object.keys(backup.responseKeys).length +
    Object.keys(backup.adminTokens).length +
    backup.registry.length;
  const blob = new Blob([JSON.stringify(backup, null, 2)], {
    type: "application/json",
  });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  const d = new Date();
  const pad = (n: number) => String(n).padStart(2, "0");
  a.href = url;
  a.download = `ansim-keys-${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}.json`;
  // blob URL은 클릭 직후 revoke하면 브라우저가 읽기 전에 해제되어 다운로드 실패 — 지연 해제
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
  return total;
}
