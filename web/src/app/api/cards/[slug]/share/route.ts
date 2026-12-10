import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { bumpCardShareCount } from "@/lib/cards";

// 카드 공유 카운트 증가 — 공유 버튼 클릭 시 호출.
// POST /api/cards/<slug>/share → { ok: true }

export async function POST(
  _req: NextRequest,
  { params }: { params: Promise<{ slug: string }> },
) {
  await connection();
  const { slug: rawSlug } = await params;
  const slug = decodeURIComponent(rawSlug);
  await bumpCardShareCount(createServiceClient(), slug);
  return NextResponse.json({ ok: true });
}
