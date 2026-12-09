import { NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { isAdminToken } from "@/lib/admin-auth";
import { findInvitationByRef } from "@/lib/slug";
import {
  countAttendees,
  deleteNotice,
  insertNotice,
  listNotices,
  markNoticeRead,
  unmarkNoticeRead,
  updateNotice,
} from "@/lib/notices";

// 앱 공지 API — GET: 목록 조회, POST: 생성/수정/삭제(admin token) + 읽음 처리
export async function GET(req: NextRequest) {
  const ref = req.nextUrl.searchParams.get("invitation") ?? "";
  const readerKey = req.nextUrl.searchParams.get("reader") ?? null;
  const adminToken = req.nextUrl.searchParams.get("admin") ?? null;
  if (!ref) return NextResponse.json({ ok: false });

  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, ref);
  if (!invitation) return NextResponse.json({ ok: false });

  const isAdmin =
    !!adminToken && isAdminToken(adminToken, invitation.admin_token);
  const notices = await listNotices(supabase, invitation.id, readerKey);
  return NextResponse.json({
    ok: true,
    notices,
    stats: isAdmin
      ? { attendeeCount: await countAttendees(supabase, invitation.id) }
      : null,
  });
}

export async function POST(req: NextRequest) {
  const body = (await req.json().catch(() => null)) as {
    ref?: string;
    token?: string;
    action?: string;
    noticeId?: string;
    title?: string;
    body?: string;
    imageUrl?: string | null;
    readerKey?: string;
    read?: boolean;
  } | null;

  const ref = typeof body?.ref === "string" ? body.ref : "";
  const action = body?.action;
  if (!ref || typeof action !== "string") {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }

  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, ref);
  if (!invitation) return NextResponse.json({ ok: false, reason: "invalid" });

  // 읽음/해제 — 공개 (readerKey만으로)
  if (action === "read" || action === "unread") {
    const noticeId = String(body?.noticeId ?? "");
    const readerKey = String(body?.readerKey ?? "");
    if (!noticeId || !readerKey) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const ok =
      action === "read"
        ? (
            await markNoticeRead(
              supabase,
              invitation.id,
              noticeId,
              readerKey,
            )
          ).ok
        : await unmarkNoticeRead(supabase, noticeId, readerKey);
    return NextResponse.json(ok ? { ok: true } : { ok: false, reason: "error" });
  }

  // 이하 관리 작업 — admin token 필수
  const token = typeof body?.token === "string" ? body.token : "";
  if (!isAdminToken(token, invitation.admin_token)) {
    return NextResponse.json({ ok: false, reason: "unauthorized" });
  }

  if (action === "create") {
    const text = String(body?.body ?? "").trim();
    const title = String(body?.title ?? "").trim() || null;
    const imageUrl =
      typeof body?.imageUrl === "string" && body.imageUrl.trim()
        ? body.imageUrl.trim()
        : null;
    if (!text || text.length > 1000) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const result = await insertNotice(
      supabase,
      invitation.id,
      title,
      text,
      imageUrl,
    );
    return result.ok
      ? NextResponse.json({ ok: true, id: result.id })
      : NextResponse.json({ ok: false, reason: "error" });
  }

  if (action === "update") {
    const noticeId = String(body?.noticeId ?? "");
    const text = String(body?.body ?? "").trim();
    const title = String(body?.title ?? "").trim() || null;
    // imageUrl: 문자열=교체, null=삭제, 필드 없음=유지
    const hasImage = body != null && "imageUrl" in body;
    const imageUrl = hasImage
      ? typeof body?.imageUrl === "string" && body.imageUrl.trim()
        ? body.imageUrl.trim()
        : null
      : undefined;
    if (!noticeId || !text || text.length > 1000) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const ok = await updateNotice(
      supabase,
      noticeId,
      invitation.id,
      title,
      text,
      imageUrl,
    );
    return ok
      ? NextResponse.json({ ok: true })
      : NextResponse.json({ ok: false, reason: "error" });
  }

  if (action === "delete") {
    const noticeId = String(body?.noticeId ?? "");
    if (!noticeId) return NextResponse.json({ ok: false, reason: "invalid" });
    const ok = await deleteNotice(supabase, noticeId, invitation.id);
    return ok
      ? NextResponse.json({ ok: true })
      : NextResponse.json({ ok: false, reason: "error" });
  }

  return NextResponse.json({ ok: false, reason: "invalid" });
}
