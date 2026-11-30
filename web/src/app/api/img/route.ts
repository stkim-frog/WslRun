import { NextResponse } from "next/server";

// OG/카카오 공유용 이미지 프록시 — Supabase Storage 이미지를 우리 도메인으로 서빙.
// 카카오 OG 스크래퍼가 Supabase(Cloudflare)를 못 읽는 문제 우회.
export async function GET(req: Request) {
  const u = new URL(req.url).searchParams.get("u");
  if (!u) return new NextResponse("missing u", { status: 400 });

  let target: URL;
  try {
    target = new URL(u);
  } catch {
    return new NextResponse("bad url", { status: 400 });
  }

  const allowed =
    target.hostname.endsWith(".supabase.co") &&
    target.pathname.startsWith("/storage/v1/object/public/place-images/");
  if (!allowed) return new NextResponse("forbidden", { status: 403 });

  const upstream = await fetch(target.toString(), {
    headers: { "User-Agent": "WslRunOG/1.0" },
    next: { revalidate: 86400 },
  });
  if (!upstream.ok) return new NextResponse("upstream error", { status: 502 });

  const body = await upstream.arrayBuffer();
  return new NextResponse(body, {
    headers: {
      "Content-Type":
        upstream.headers.get("content-type") ?? "application/octet-stream",
      "Cache-Control": "public, max-age=86400",
    },
  });
}
