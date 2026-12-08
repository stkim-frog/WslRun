import { connection, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// AI 이미지 풀 조회 — api-usage/ai-image-index.json 매니페스트를 읽어
// 카테고리/화풍/이미지 매체별로 그룹핑 가능한 목록을 반환한다.
// GET /api/ai-image-pool → { ok, images: [...] } (최신순)
//
// CacheEntry.bucket 형식:
//   신규: "<category>|<theme>|<imageStyle>"  (imageStyle: illustration|photo)
//   구형: "<category>|<theme>"               (imageStyle는 illustration으로 간주)

const USAGE_BUCKET = "api-usage";
const IMAGE_INDEX_PATH = "ai-image-index.json";

type PoolImage = {
  url: string;
  category: string;
  theme: string;
  imageStyle: string;
  quality: string;
  phrase: string;
  uses: number;
  created: number;
};

export async function GET() {
  await connection();
  try {
    const supabase = createServiceClient();
    const { data, error } = await supabase.storage
      .from(USAGE_BUCKET)
      .download(IMAGE_INDEX_PATH);
    if (error || !data) {
      return NextResponse.json({ ok: true, images: [] });
    }
    const index = JSON.parse(await data.text()) as Record<
      string,
      {
        bucket?: string;
        url?: string;
        quality?: string;
        phrase?: string;
        uses?: number;
        created?: number;
      }
    >;

    const seen = new Set<string>();
    const images: PoolImage[] = [];
    for (const e of Object.values(index)) {
      if (typeof e.url !== "string" || e.url === "" || seen.has(e.url)) {
        continue;
      }
      seen.add(e.url);
      const parts = (e.bucket ?? "").split("|");
      images.push({
        url: e.url,
        category: parts[0] ?? "",
        theme: parts[1] ?? "",
        imageStyle: parts[2] ?? "illustration",
        quality: e.quality ?? "free",
        phrase: e.phrase ?? "",
        uses: typeof e.uses === "number" ? e.uses : 0,
        created: typeof e.created === "number" ? e.created : 0,
      });
    }
    images.sort((a, b) => b.created - a.created);
    return NextResponse.json({ ok: true, images });
  } catch {
    return NextResponse.json({ ok: false, images: [] });
  }
}
