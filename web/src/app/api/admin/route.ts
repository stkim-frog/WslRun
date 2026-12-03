import { NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { isAdminToken } from "@/lib/admin-auth";
import { findInvitationByRef } from "@/lib/slug";

// 앱 관리자 API — 토큰 검증 후 제한된 작업만 허용 (verify/update/delete/reset/reschedule/add_capacity)
export async function POST(req: NextRequest) {
  const body = (await req.json().catch(() => null)) as {
    ref?: string;
    token?: string;
    action?: string;
    eventAt?: string;
    increment?: number;
    title?: string;
    capacity?: number;
    placeName?: string;
    placeAddress?: string;
    placeUrl?: string;
    description?: string;
    imageUrl?: string | null;
    imageEncPath?: string | null;
    respPubkey?: string;
    locked?: boolean;
  } | null;

  const ref = typeof body?.ref === "string" ? body.ref : "";
  const token = typeof body?.token === "string" ? body.token : "";
  const action = body?.action;
  if (!ref || !token || typeof action !== "string") {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }

  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, ref);
  if (!invitation || !isAdminToken(token, invitation.admin_token)) {
    return NextResponse.json({ ok: false, reason: "unauthorized" });
  }

  if (action === "verify") {
    return NextResponse.json({ ok: true });
  }

  if (action === "reschedule") {
    const eventAt = new Date(String(body?.eventAt ?? ""));
    if (Number.isNaN(eventAt.getTime())) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const { error } = await supabase
      .from("invitation")
      .update({ event_at: eventAt.toISOString() })
      .eq("id", invitation.id);
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  if (action === "update") {
    const title = String(body?.title ?? "").trim();
    const eventAt = new Date(String(body?.eventAt ?? ""));
    const capacity = Number(body?.capacity);
    if (!title || Number.isNaN(eventAt.getTime()) || !Number.isInteger(capacity) || capacity <= 0) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const placeUrl = normalizeUrl(String(body?.placeUrl ?? ""));
    // 이미지 교체 시 E2EE 필드 함께 처리 — imageUrl 명시 = 새 이미지
    const hasNewImage = body != null && "imageUrl" in body;
    const imageEncPath =
      typeof body?.imageEncPath === "string" && body.imageEncPath.trim()
        ? body.imageEncPath.trim()
        : null;
    const updatePayload: Record<string, unknown> = {
      title,
      description: String(body?.description ?? "").trim() || null,
      event_at: eventAt.toISOString(),
      place_name: String(body?.placeName ?? "").trim() || null,
      place_address: String(body?.placeAddress ?? "").trim() || null,
      place_url: placeUrl,
      // imageUrl이 명시된 경우에만 교체 (undefined=유지, null=삭제)
      ...(hasNewImage ? { place_image_url: body.imageUrl ?? null } : {}),
      ...(hasNewImage
        ? { place_image_enc_path: imageEncPath }
        : {}),
      capacity,
    };
    let { error } = await supabase
      .from("invitation")
      .update(updatePayload)
      .eq("id", invitation.id);
    // E2EE 마이그레이션 미적용 환경 폴백 — 컬럼 없으면 필드 제외 재시도
    if (error?.message?.includes("place_image_enc_path")) {
      delete updatePayload.place_image_enc_path;
      ({ error } = await supabase
        .from("invitation")
        .update(updatePayload)
        .eq("id", invitation.id));
    }
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  if (action === "delete") {
    // response는 FK on delete cascade로 함께 삭제됨
    const { error } = await supabase
      .from("invitation")
      .delete()
      .eq("id", invitation.id);
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  if (action === "reset") {
    const { error } = await supabase
      .from("response")
      .delete()
      .eq("invitation_id", invitation.id);
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  // 응답 E2EE 공개키 등록 — 레거시 초대장(키 없는 기존 초대장)용
  if (action === "set_resp_pubkey") {
    const pub = String(body?.respPubkey ?? "").trim();
    if (!/^[A-Za-z0-9_-]{80,100}$/.test(pub)) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const { error } = await supabase
      .from("invitation")
      .update({ response_pubkey: pub })
      .eq("id", invitation.id);
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  // 링크 잠금/해제 — 일시 비활성화(데이터 보존), 영구 삭제와 분리 (REQ-034)
  if (action === "set_locked") {
    const locked = body?.locked === true;
    const { error } = await supabase
      .from("invitation")
      .update({ locked })
      .eq("id", invitation.id);
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  if (action === "add_capacity") {
    const increment = Number(body?.increment);
    if (!Number.isInteger(increment) || increment <= 0 || increment > 100) {
      return NextResponse.json({ ok: false, reason: "invalid" });
    }
    const { error } = await supabase
      .from("invitation")
      .update({ capacity: invitation.capacity + increment })
      .eq("id", invitation.id);
    if (error) {
      return NextResponse.json({ ok: false, reason: "error" });
    }
    return NextResponse.json({ ok: true });
  }

  return NextResponse.json({ ok: false, reason: "invalid" });
}

// URL 정규화 — 스킴 없으면 https:// 부착, 파싱 불가 시 null
function normalizeUrl(raw: string): string | null {
  const s = raw.trim();
  if (!s) return null;
  const withScheme = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(s) ? s : `https://${s}`;
  try {
    const u = new URL(withScheme);
    return u.protocol === "http:" || u.protocol === "https:" ? withScheme : null;
  } catch {
    return null;
  }
}
