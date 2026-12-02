// 마스터 관리자 키(ADMIN_TOKEN env) 또는 초대장별 admin_token — 둘 중 하나면 관리자
export function isAdminToken(token: string, invitationToken: string): boolean {
  const master = process.env.ADMIN_TOKEN;
  return (
    (master != null && master !== "" && token === master) ||
    token === invitationToken
  );
}
