import { connection, NextRequest, NextResponse } from "next/server";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// Pixabay 이미지 검색 프록시 — API 키를 서버 env에만 두고 결과만 반환.
// 사용: GET /api/pixabay-search?q=카페&per_page=24

export async function GET(req: NextRequest) {
  await connection();
  const q = req.nextUrl.searchParams.get("q")?.trim();
  if (!q) {
    return NextResponse.json({ error: "q 파라미터가 필요합니다" }, { status: 400 });
  }
  const key = process.env.PIXABAY_API_KEY;
  if (!key) {
    return NextResponse.json(
      { error: "PIXABAY_API_KEY가 설정되지 않았습니다" },
      { status: 500 },
    );
  }
  const perPage = Math.min(
    Number(req.nextUrl.searchParams.get("per_page")) || 24,
    200,
  );
  const page = Math.max(Number(req.nextUrl.searchParams.get("page")) || 1, 1);

  const url =
    "https://pixabay.com/api/" +
    `?key=${key}&q=${encodeURIComponent(q)}` +
    `&image_type=photo&safesearch=true&per_page=${perPage}&page=${page}`;

  try {
    const res = await fetch(url, { cache: "no-store" });
    if (!res.ok) {
      return NextResponse.json(
        { error: `Pixabay API 오류 (${res.status})` },
        { status: 502 },
      );
    }
    const data = await res.json();
    const hits = (data.hits ?? []).map(
      (h: {
        id: number;
        previewURL: string;
        webformatURL: string;
        largeImageURL: string;
      }) => ({
        id: h.id,
        thumb: h.previewURL,
        // 업로드용은 largeImage(1280px) — 모바일 상세 표시 화질 확보
        full: h.largeImageURL,
      }),
    );
    return NextResponse.json({
      ok: true,
      total: data.totalHits ?? 0,
      photos: hits,
    });
  } catch {
    return NextResponse.json({ error: "Pixabay 검색 실패" }, { status: 502 });
  }
}
