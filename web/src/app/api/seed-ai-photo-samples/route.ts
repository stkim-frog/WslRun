import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { createUniqueSlug } from "@/lib/slug";
import { suggestBgm } from "@/lib/bgm";
import { SAMPLES } from "@/lib/sample-defs";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시
export const maxDuration = 300;

// 홈 화면 "테마별 미리보기"용 AI 실사사진 샘플 초대장 시드 — 1회성 운영용.
// POST /api/seed-ai-photo-samples  Authorization: Bearer $CRON_SECRET
// 카테고리별 /api/generate-image를 imageStyle:"photo"로 호출해 실사풍 AI 이미지를
// 받은 뒤 invitation 레코드 생성 후 { category: slug } 반환.
// 생성 이미지는 ai-image-index에 등록돼 cleanup-images 고아 삭제에서 보호된다.

async function generateSampleImage(
  origin: string,
  s: (typeof SAMPLES)[number],
): Promise<string | null> {
  try {
    const res = await fetch(`${origin}/api/generate-image`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        theme: s.theme,
        imageStyle: "photo",
        phrase: `${s.category} ${s.title} ${s.greeting}`,
        category: s.category.replace(/^[^\w가-힣]+/u, ""),
        fresh: false,
      }),
      signal: AbortSignal.timeout(120_000),
    });
    const data = (await res.json().catch(() => null)) as {
      ok?: boolean;
      url?: string;
    } | null;
    return data?.ok && typeof data.url === "string" ? data.url : null;
  } catch {
    return null;
  }
}

// 다음 토요일 19:00 KST
function nextSaturday(): string {
  const d = new Date();
  const add = (6 - d.getDay() + 7) % 7 || 7;
  d.setDate(d.getDate() + add);
  d.setHours(19, 0, 0, 0);
  return d.toISOString();
}

export async function POST(req: NextRequest) {
  await connection();
  const secret = process.env.CRON_SECRET;
  if (secret && req.headers.get("authorization") !== `Bearer ${secret}`) {
    return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  }

  const catsParam = req.nextUrl.searchParams.get("categories");
  const defs = catsParam
    ? SAMPLES.filter((s) => catsParam.split("|").includes(s.category))
    : SAMPLES;

  const origin = new URL(req.url).origin;
  const supabase = createServiceClient();
  const eventAt = nextSaturday();
  const results: Record<string, string> = {};
  const errors: { category: string; error: string }[] = [];

  // 1) 이미지 생성은 카테고리별 독립 호출 — 병렬로 실행해 함수 타임아웃 회피
  const images = await Promise.all(
    defs.map(async (s) => ({
      category: s.category,
      url: await generateSampleImage(origin, s),
    })),
  );

  // 2) invitation 레코드 생성
  for (let i = 0; i < defs.length; i++) {
    const s = defs[i];
    const imageUrl = images[i].url;
    if (!imageUrl) {
      errors.push({ category: s.category, error: "image generate failed" });
      continue;
    }
    try {
      const slug = await createUniqueSlug(supabase);
      const { error } = await supabase.from("invitation").insert({
        slug,
        title: s.title,
        description: s.greeting,
        event_at: eventAt,
        place_name: s.placeName,
        place_image_url: imageUrl,
        capacity: s.capacity,
        bgm: suggestBgm(`${s.category} ${s.title}`),
      });
      if (error) throw new Error(`insert: ${error.message}`);
      results[s.category] = slug;
    } catch (e) {
      errors.push({
        category: s.category,
        error: e instanceof Error ? e.message : String(e),
      });
    }
  }

  return NextResponse.json({ ok: errors.length === 0, results, errors });
}
