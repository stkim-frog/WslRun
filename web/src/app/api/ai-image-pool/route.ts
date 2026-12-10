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
// Pixabay 추천 사진 풀 — R2 pixabay-pool/ 이미지를 동일 목록에 병합.
// quality="pixabay"로 구분해 클라이언트가 출처 배지를 표시한다.
const PIXABAY_INDEX_PATH = "pixabay-image-index.json";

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

async function downloadIndex(
  supabase: ReturnType<typeof createServiceClient>,
  path: string,
): Promise<Record<string, Record<string, unknown>> | null> {
  try {
    const { data, error } = await supabase.storage
      .from(USAGE_BUCKET)
      .download(path);
    if (error || !data) return null;
    const parsed = JSON.parse(await data.text());
    return parsed && typeof parsed === "object" ? parsed : null;
  } catch {
    return null;
  }
}

export async function GET() {
  await connection();
  try {
    const supabase = createServiceClient();
    const index = await downloadIndex(supabase, IMAGE_INDEX_PATH);

    const seen = new Set<string>();
    const images: PoolImage[] = [];
    for (const e of Object.values(index ?? {})) {
      if (typeof e.url !== "string" || e.url === "" || seen.has(e.url)) {
        continue;
      }
      seen.add(e.url);
      const parts = (typeof e.bucket === "string" ? e.bucket : "").split("|");
      images.push({
        url: e.url,
        category: parts[0] ?? "",
        theme: parts[1] ?? "",
        imageStyle: parts[2] ?? "illustration",
        quality: typeof e.quality === "string" ? e.quality : "free",
        phrase: typeof e.phrase === "string" ? e.phrase : "",
        uses: typeof e.uses === "number" ? e.uses : 0,
        created: typeof e.created === "number" ? e.created : 0,
      });
    }

    // Pixabay 추천 사진 풀 병합 — 실사(photo) 이미지, 화풍(theme) 없음
    const pixabayIndex = await downloadIndex(supabase, PIXABAY_INDEX_PATH);
    if (pixabayIndex) {
      for (const e of Object.values(pixabayIndex)) {
        const url =
          typeof e.full === "string" && e.full
            ? e.full
            : typeof e.thumb === "string"
              ? e.thumb
              : "";
        if (!url || seen.has(url)) continue;
        seen.add(url);
        images.push({
          url,
          category: typeof e.category === "string" ? e.category : "",
          theme: "",
          imageStyle: "photo",
          quality: "pixabay",
          phrase: typeof e.query === "string" ? e.query : "",
          uses: typeof e.uses === "number" ? e.uses : 0,
          created: typeof e.created === "number" ? e.created : 0,
        });
      }
    }

    images.sort((a, b) => b.created - a.created);
    return NextResponse.json({ ok: true, images });
  } catch {
    return NextResponse.json({ ok: false, images: [] });
  }
}
