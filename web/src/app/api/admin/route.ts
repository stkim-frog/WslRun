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
