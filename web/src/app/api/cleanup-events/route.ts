import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { r2Delete, R2_PUBLIC_BASE } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 각 핸들러에서 await connection()으로 런타임 전용 표시

// 모임 종료 후 처리 크론 — Vercel Cron이 매일 호출 (vercel.json crons)
// 1) post_event_action='hide' + event_at 경과 + 미잠금 → locked=true (링크 비공개)
// 2) post_event_action='delete' + delete_after 경과 → 초대장 삭제
//    (response/notices/notice_reads는 invitation FK cascade로 함께 삭제)
//    + R2 이미지 정리 — 사용자 업로드 키만 삭제하고 공유 풀(ai/, pixabay-pool/,
//    bgm/, store/, apk/)과 og-default.png은 절대 건드리지 않는다.

// 삭제 허용 키 패턴 — image-upload prefix(prev/enc/share/pub/app) + 루트 uuid 파일
const SAFE_DELETE_KEY =
  /^(prev|enc|share|pub|app)-[0-9a-f-]+\.|^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\./;

function r2KeyFromUrl(url: string | null): string | null {
  if (!url?.startsWith(`${R2_PUBLIC_BASE}/`)) return null;
  const key = decodeURIComponent(
    url.slice(R2_PUBLIC_BASE.length + 1).split("?")[0],
  );
  return SAFE_DELETE_KEY.test(key) ? key : null;
}

export async function GET(req: NextRequest) {
  await connection();
  const secret = process.env.CRON_SECRET;
  if (secret && req.headers.get("authorization") !== `Bearer ${secret}`) {
    return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  }

  const supabase = createServiceClient();
  const nowIso = new Date().toISOString();

  // 1) 종료 후 비공개 — event_at이 지났는데 아직 잠기지 않은 hide 대상 잠금
  const { data: hideRows, error: hideErr } = await supabase
    .from("invitation")
    .update({ locked: true })
    .eq("post_event_action", "hide")
    .lt("event_at", nowIso)
    .or("locked.is.null,locked.eq.false")
    .select("id");
  if (hideErr) {
    return NextResponse.json({ error: hideErr.message }, { status: 500 });
  }

  // 2) 자동 삭제 — delete_after가 지난 delete 대상
  const { data: delRows, error: delErr } = await supabase
    .from("invitation")
    .select("id,place_image_url,place_image_enc_path")
    .eq("post_event_action", "delete")
    .lt("delete_after", nowIso);
  if (delErr) {
    return NextResponse.json({ error: delErr.message }, { status: 500 });
  }

  const ids = (delRows ?? []).map((r) => r.id as string);
  let deletedInv = 0;
  let deletedFiles = 0;

  if (ids.length > 0) {
    // 공지 첨부 이미지 키 수집 (notices.image_url)
    const imageKeys = new Set<string>();
    for (const r of delRows ?? []) {
      const k1 = r2KeyFromUrl(r.place_image_url as string | null);
      if (k1) imageKeys.add(k1);
      const enc = r.place_image_enc_path as string | null;
      if (enc && SAFE_DELETE_KEY.test(enc)) imageKeys.add(enc);
    }
    const { data: noticeRows } = await supabase
      .from("notices")
      .select("image_url")
      .in("invitation_id", ids);
    for (const n of noticeRows ?? []) {
      const k = r2KeyFromUrl(n.image_url as string | null);
      if (k) imageKeys.add(k);
    }

    // 초대장 삭제 — response/notices/notice_reads는 FK cascade
    const { error: delInvErr } = await supabase
      .from("invitation")
      .delete()
      .in("id", ids);
    if (delInvErr) {
      return NextResponse.json({ error: delInvErr.message }, { status: 500 });
    }
    deletedInv = ids.length;

    // R2 이미지 삭제 — 실패해도 DB 삭제는 유지 (고아 이미지는 cleanup-images가 정리)
    if (imageKeys.size > 0) {
      deletedFiles = await r2Delete([...imageKeys]);
    }
  }

  return NextResponse.json({
    ok: true,
    locked: hideRows?.length ?? 0,
    deleted: deletedInv,
    files: deletedFiles,
  });
}
