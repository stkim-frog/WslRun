import type { SupabaseClient } from "@supabase/supabase-js";

// 공지사항 — notices 본문 + notice_reads 확인 기록.
// 모든 접근은 service_role 경유 (anon grant 없음 — notice_reads는 개인키 포함).

export interface NoticeItem {
  id: string;
  title: string | null;
  body: string;
  imageUrl: string | null;
  createdAt: string;
  updatedAt: string;
  readCount: number;
  respondentReadCount: number;
  readByMe: boolean;
}

interface NoticeRow {
  id: string;
  invitation_id: string;
  title: string | null;
  body: string;
  image_url?: string | null;
  created_at: string;
  updated_at: string;
}

interface ReadRow {
  notice_id: string;
  reader_key: string;
  is_respondent: boolean;
}

// 공지 목록 + 읽음 통계. readerKey가 있으면 readByMe 포함.
export async function listNotices(
  supabase: SupabaseClient,
  invitationId: string,
  readerKey?: string | null,
): Promise<NoticeItem[]> {
  // image_url 컬럼은 후속 마이그레이션 — 미적용 환경은 구 컬럼으로 재조회
  let { data: notices, error } = await supabase
    .from("notices")
    .select("id,invitation_id,title,body,image_url,created_at,updated_at")
    .eq("invitation_id", invitationId)
    .order("created_at", { ascending: false });
  if (error) {
    const fallback = await supabase
      .from("notices")
      .select("id,invitation_id,title,body,created_at,updated_at")
      .eq("invitation_id", invitationId)
      .order("created_at", { ascending: false });
    notices = fallback.data as unknown as typeof notices;
    error = fallback.error;
  }
  if (error || !notices || notices.length === 0) return [];

  const ids = (notices as NoticeRow[]).map((n) => n.id);
  const { data: reads } = await supabase
    .from("notice_reads")
    .select("notice_id,reader_key,is_respondent")
    .in("notice_id", ids);
  const readRows = (reads ?? []) as ReadRow[];

  const byNotice = new Map<string, { total: number; resp: number; mine: Set<string> }>();
  for (const r of readRows) {
    const e = byNotice.get(r.notice_id) ?? { total: 0, resp: 0, mine: new Set<string>() };
    e.total += 1;
    if (r.is_respondent) e.resp += 1;
    if (readerKey && r.reader_key === readerKey) e.mine.add(r.reader_key);
    byNotice.set(r.notice_id, e);
  }

  return (notices as NoticeRow[]).map((n) => {
    const s = byNotice.get(n.id);
    return {
      id: n.id,
      title: n.title,
      body: n.body,
      imageUrl: n.image_url ?? null,
      createdAt: n.created_at,
      updatedAt: n.updated_at,
      readCount: s?.total ?? 0,
      respondentReadCount: s?.resp ?? 0,
      readByMe: !!(readerKey && s?.mine.has(readerKey)),
    };
  });
}

// 참석 응답자 수 (정원 집계와 동일 기준 — rsvp_status ?? status == 'attend')
export async function countAttendees(
  supabase: SupabaseClient,
  invitationId: string,
): Promise<number> {
  const { data } = await supabase
    .from("response")
    .select("rsvp_status,status")
    .eq("invitation_id", invitationId);
  return ((data ?? []) as { rsvp_status: string | null; status: string | null }[]).filter(
    (r) => (r.rsvp_status ?? r.status) === "attend",
  ).length;
}

export async function insertNotice(
  supabase: SupabaseClient,
  invitationId: string,
  title: string | null,
  body: string,
  imageUrl?: string | null,
): Promise<{ ok: boolean; id?: string }> {
  // image_url은 후속 마이그레이션 컬럼 — 값이 있을 때만 포함해 구 스키마에서도 동작
  const payload: Record<string, unknown> = {
    invitation_id: invitationId,
    title,
    body,
    ...(imageUrl ? { image_url: imageUrl } : {}),
  };
  let { data, error } = await supabase
    .from("notices")
    .insert(payload)
    .select("id")
    .single();
  if (error?.message?.includes("image_url")) {
    delete payload.image_url;
    ({ data, error } = await supabase
      .from("notices")
      .insert(payload)
      .select("id")
      .single());
  }
  if (error || !data) return { ok: false };
  return { ok: true, id: data.id as string };
}

export async function updateNotice(
  supabase: SupabaseClient,
  noticeId: string,
  invitationId: string,
  title: string | null,
  body: string,
  imageUrl?: string | null,
): Promise<boolean> {
  const payload: Record<string, unknown> = {
    title,
    body,
    updated_at: new Date().toISOString(),
    // imageUrl 명시 시에만 교체 (undefined=유지, null=삭제, string=새 이미지)
    ...(imageUrl !== undefined ? { image_url: imageUrl } : {}),
  };
  let { error } = await supabase
    .from("notices")
    .update(payload)
    .eq("id", noticeId)
    .eq("invitation_id", invitationId);
  if (error?.message?.includes("image_url")) {
    delete payload.image_url;
    ({ error } = await supabase
      .from("notices")
      .update(payload)
      .eq("id", noticeId)
      .eq("invitation_id", invitationId));
  }
  return !error;
}

export async function deleteNotice(
  supabase: SupabaseClient,
  noticeId: string,
  invitationId: string,
): Promise<boolean> {
  const { error } = await supabase
    .from("notices")
    .delete()
    .eq("id", noticeId)
    .eq("invitation_id", invitationId);
  return !error;
}

// 공지 확인 기록 — readerKey가 이 초대장의 응답자 respondent_key와 일치하면
// is_respondent=true (주최자의 "참석자 확인 n/m" 집계용). 미응답자도 기록 가능.
export async function markNoticeRead(
  supabase: SupabaseClient,
  invitationId: string,
  noticeId: string,
  readerKey: string,
): Promise<{ ok: boolean; isRespondent: boolean }> {
  const key = readerKey.trim().slice(0, 200);
  if (!key) return { ok: false, isRespondent: false };

  // 공지가 이 초대장 소속인지 확인
  const { data: notice } = await supabase
    .from("notices")
    .select("id")
    .eq("id", noticeId)
    .eq("invitation_id", invitationId)
    .maybeSingle();
  if (!notice) return { ok: false, isRespondent: false };

  // 응답자 여부 — response.respondent_key 매칭
  const { data: resp } = await supabase
    .from("response")
    .select("id")
    .eq("invitation_id", invitationId)
    .eq("respondent_key", key)
    .limit(1)
    .maybeSingle();
  const isRespondent = !!resp;

  const { error } = await supabase.from("notice_reads").upsert(
    {
      notice_id: noticeId,
      reader_key: key,
      is_respondent: isRespondent,
      read_at: new Date().toISOString(),
    },
    { onConflict: "notice_id,reader_key", ignoreDuplicates: false },
  );
  return { ok: !error, isRespondent };
}

// 확인 해제 (토글) — reader 본인의 기록만 삭제
export async function unmarkNoticeRead(
  supabase: SupabaseClient,
  noticeId: string,
  readerKey: string,
): Promise<boolean> {
  const { error } = await supabase
    .from("notice_reads")
    .delete()
    .eq("notice_id", noticeId)
    .eq("reader_key", readerKey.trim().slice(0, 200));
  return !error;
}
