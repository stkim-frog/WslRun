import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { getCard } from "@/lib/cards";

// 인사 카드 공개 조회 — 앱 카드 뷰용.
// GET /api/cards/<slug> → { ok, card } (admin_token 등 비공개 필드 없음)

export async function GET(
  _req: NextRequest,
  { params }: { params: Promise<{ slug: string }> },
) {
  await connection();
  const { slug: rawSlug } = await params;
  const slug = decodeURIComponent(rawSlug);
  const card = await getCard(createServiceClient(), slug);
  if (!card) {
    return NextResponse.json({ ok: false }, { status: 404 });
  }
  return NextResponse.json({ ok: true, card });
}
