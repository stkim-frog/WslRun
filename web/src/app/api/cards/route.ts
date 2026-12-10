import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { CARD_KINDS, createCardRecord, type CardKind } from "@/lib/cards";

// 인사 카드 생성 — 앱/웹 공용 JSON API.
// POST /api/cards  { kind, recipient?, message, sender?, image_url?, theme?, image_style? }
// → { ok, slug, url }  (url = /c/<slug>)

export async function POST(req: NextRequest) {
  await connection();
  try {
    const body = (await req.json()) as Record<string, unknown>;
    const kind = String(body.kind ?? "") as CardKind;
    const message = String(body.message ?? "").trim();
    if (!CARD_KINDS.some((k) => k.id === kind) || !message) {
      return NextResponse.json({ ok: false, error: "invalid" }, { status: 400 });
    }

    const imageUrl = String(body.image_url ?? "").trim();
    const record = await createCardRecord(createServiceClient(), {
      kind,
      recipient: String(body.recipient ?? "").trim() || null,
      message: message.slice(0, 500),
      sender: String(body.sender ?? "").trim() || null,
      image_url: imageUrl.startsWith("https://") ? imageUrl : null,
      theme: String(body.theme ?? "").trim() || null,
      image_style: String(body.image_style ?? "").trim() || null,
    });
    if (!record) {
      return NextResponse.json({ ok: false, error: "create" }, { status: 500 });
    }
    return NextResponse.json({
      ok: true,
      slug: record.slug,
      url: `/c/${encodeURIComponent(record.slug)}`,
    });
  } catch {
    return NextResponse.json({ ok: false, error: "create" }, { status: 500 });
  }
}
