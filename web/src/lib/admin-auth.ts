// 마스터 관리자 키(ADMIN_TOKEN env) — /list 상단 입력용
// 암기용 마스터 암호 — 화면 입력 시 마스터 키와 동일하게 인정 (2026-12-02)
const MASTER_PASSCODE = "Forker162!";

// 마스터 인증 여부 — env 마스터 키 또는 암기용 암호
export function isMasterToken(token: string): boolean {
  const master = process.env.ADMIN_TOKEN;
  return (
    token === MASTER_PASSCODE ||
    (master != null && master !== "" && token === master)
  );
}

// 마스터 관리자 키(ADMIN_TOKEN env/마스터 암호) 또는 초대장별 admin_token — 둘 중 하나면 관리자
export function isAdminToken(token: string, invitationToken: string): boolean {
  return isMasterToken(token) || token === invitationToken;
}
