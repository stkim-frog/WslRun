// 마스터 관리자 키(ADMIN_TOKEN env) — /list 상단 입력용
// 마스터 암호 — MASTER_PASSCODE env. 설정 시 마스터 키와 동일 권한 (2026-12-02)
export function isMasterToken(token: string): boolean {
  const master = process.env.ADMIN_TOKEN;
  const passcode = process.env.MASTER_PASSCODE;
  return (
    (passcode != null && passcode !== "" && token === passcode) ||
    (master != null && master !== "" && token === master)
  );
}

// 마스터 관리자 키(ADMIN_TOKEN env/마스터 암호) 또는 초대장별 admin_token — 둘 중 하나면 관리자
export function isAdminToken(token: string, invitationToken: string): boolean {
  return isMasterToken(token) || token === invitationToken;
}
