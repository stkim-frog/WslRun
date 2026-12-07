import { NextResponse } from "next/server";
import { r2List, r2PublicUrl } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — env/외부 API는 런타임에만 사용
export const dynamic = "force-dynamic";

// AI 생성 이미지 갤러리 목록 — R2 wslrun-images/ai/ prefix 스캔
// GET /api/ai-images → { ok, images: [{name, url}] } (최신순 48개)

export async function GET() {
  const objects = await r2List("ai/");
  const images = objects
    .filter((o) => o.key.endsWith(".jpg") || o.key.endsWith(".png"))
    .sort((a, b) => (b.lastModified ?? "").localeCompare(a.lastModified ?? ""))
    .slice(0, 48)
    .map((o) => ({
      name: o.key.slice("ai/".length),
      url: r2PublicUrl(o.key),
    }));
  return NextResponse.json({ ok: true, images });
}
