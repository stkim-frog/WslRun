import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { createUniqueSlug } from "@/lib/slug";
import { r2Put, r2PublicUrl } from "@/lib/r2";
import { buildWatermarkSvg } from "@/lib/watermark-svg";
import { WATERMARK_REF_HEIGHT, WATERMARK_REF_WIDTH } from "@/lib/watermark";
import { suggestBgm } from "@/lib/bgm";
import { SAMPLES } from "@/lib/sample-defs";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// 홈 화면 "테마별 미리보기"용 샘플 초대장 시드 — 1회성 운영용.
// POST /api/seed-samples  Authorization: Bearer $CRON_SECRET
// 각 카테고리별 Pixabay 실사 사진 1장 → 리사이즈+워터마크 → R2 업로드 →
// invitation 레코드 생성 후 { category: slug } 반환.
// AI 일러스트 샘플은 /api/seed-ai-samples 사용.

const IMAGE_MAX_DIM = 1600;
const IMAGE_QUALITY = 82;

async function processSampleImage(
  bytes: Buffer,
  title: string,
): Promise<Uint8Array> {
  const sharp = (await import("sharp")).default;
  const resized = await sharp(bytes)
    .rotate()
    .resize({
      width: IMAGE_MAX_DIM,
      height: IMAGE_MAX_DIM,
      fit: "inside",
      withoutEnlargement: true,
    })
    .jpeg({ quality: IMAGE_QUALITY, mozjpeg: true })
    .toBuffer({ resolveWithObject: true });

  const { width, height } = resized.info;
  const scale = Math.min(
    width / WATERMARK_REF_WIDTH,
    (height / WATERMARK_REF_HEIGHT) * 0.5,
  );
  const overlayW = Math.round(WATERMARK_REF_WIDTH * scale);
  const overlayH = Math.round(WATERMARK_REF_HEIGHT * scale);
  const svg = await buildWatermarkSvg(title);
  const overlay = await sharp(Buffer.from(svg))
    .resize({ width: overlayW, height: overlayH, fit: "fill" })
    .png()
    .toBuffer();
  const buf = await sharp(resized.data)
    .composite([{ input: overlay, left: width - overlayW, top: height - overlayH }])
    .jpeg({ quality: IMAGE_QUALITY, mozjpeg: true })
    .toBuffer();
  return new Uint8Array(buf);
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
  const pixabayKey = process.env.PIXABAY_API_KEY;
  if (!pixabayKey) {
    return NextResponse.json({ error: "PIXABAY_API_KEY 미설정" }, { status: 500 });
  }

  const supabase = createServiceClient();
  const eventAt = nextSaturday();
  const results: Record<string, string> = {};
  const errors: { category: string; error: string }[] = [];
  const catsParam = req.nextUrl.searchParams.get("categories");
  const defs = catsParam
    ? SAMPLES.filter((s) => catsParam.split("|").includes(s.category))
    : SAMPLES;

  for (const s of defs) {
    try {
      // 1) Pixabay 검색 → 첫 결과 largeImageURL 다운로드
      const searchUrl =
        "https://pixabay.com/api/" +
        `?key=${pixabayKey}&q=${encodeURIComponent(s.query)}` +
        "&image_type=photo&safesearch=true&per_page=3";
      const search = await fetch(searchUrl, { cache: "no-store" });
      const data = await search.json();
      const imgUrl = data?.hits?.[0]?.largeImageURL as string | undefined;
      if (!imgUrl) throw new Error("pixabay no result");
      const imgRes = await fetch(imgUrl);
      if (!imgRes.ok) throw new Error(`image fetch ${imgRes.status}`);
      const raw = Buffer.from(await imgRes.arrayBuffer());

      // 2) 리사이즈 + 워터마크 → R2
      const processed = await processSampleImage(raw, s.title);
      const path = `${crypto.randomUUID()}.jpg`;
      const ok = await r2Put(path, processed, "image/jpeg");
      if (!ok) throw new Error("r2 upload failed");
      const imageUrl = r2PublicUrl(path);

      // 3) invitation 레코드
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
