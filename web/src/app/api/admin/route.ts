import { NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { isAdminToken } from "@/lib/admin-auth";
import { findInvitationByRef } from "@/lib/slug";

// 앱 관리자 API — 토큰 검증 후 제한된 작업만 허용 (verify/reschedule/add_capacity)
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
    const { error } = await supabase
      .from("invitation")
      .update({
        title,
        description: String(body?.description ?? "").trim() || null,
        event_at: eventAt.toISOString(),
        place_name: String(body?.placeName ?? "").trim() || null,
        place_address: String(body?.placeAddress ?? "").trim() || null,
        place_url: placeUrl,
        // imageUrl이 명시된 경우에만 교체 (undefined=유지, null=삭제)
        ...(body && "imageUrl" in body ? { place_image_url: body.imageUrl ?? null } : {}),
        capacity,
      })
      .eq("id", invitation.id);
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
