import { connection, NextResponse } from "next/server";
import { r2List, r2PublicUrl } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// AI 생성 이미지 갤러리 목록 — R2 wslrun-images/ai/ prefix 스캔
// GET /api/ai-images → { ok, images: [{name, url}] } (최신순 48개)

export async function GET() {
  await connection();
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
