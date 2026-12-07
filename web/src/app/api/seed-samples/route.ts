import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { createUniqueSlug } from "@/lib/slug";
import { r2Put, r2PublicUrl } from "@/lib/r2";
import { buildWatermarkSvg } from "@/lib/watermark-svg";
import { WATERMARK_REF_HEIGHT, WATERMARK_REF_WIDTH } from "@/lib/watermark";
import { suggestBgm } from "@/lib/bgm";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// 홈 화면 "테마별 미리보기"용 샘플 초대장 시드 — 1회성 운영용.
// POST /api/seed-samples  Authorization: Bearer $CRON_SECRET
// 각 카테고리별 Pixabay 실사 사진 1장 → 리사이즈+워터마크 → R2 업로드 →
// invitation 레코드 생성 후 { category: slug } 반환.

const IMAGE_MAX_DIM = 1600;
const IMAGE_QUALITY = 82;

interface SampleDef {
  category: string;
  title: string;
  query: string; // Pixabay 영문 검색어
  placeName: string;
  capacity: number;
  greeting: string;
}

// create-wizard CATEGORIES 15종과 동일 순서/이름 유지 필수
const SAMPLES: SampleDef[] = [
  { category: "🎄 크리스마스", title: "크리스마스 디너 모임", query: "christmas dinner table", placeName: "브런치하우스 압구정", capacity: 12, greeting: "크리스마스가 다가왔어요! 따뜻한 디너와 함께 즐거운 연말을 보내요." },
  { category: "🍻 팀 회식", title: "금요일 팀 회식", query: "korean bbq restaurant", placeName: "홍대 푸드트럭 거리", capacity: 15, greeting: "한 주 수고했어요! 맛있는 고기와 시원한 맥주로 회식해요." },
  { category: "🥂 연말 파티", title: "연말 송년 파티", query: "new year eve party", placeName: "여의도 루프탑 바", capacity: 30, greeting: "올해도 수고 많으셨어요! 새해를 앞두고 다 같이 떠들어요." },
  { category: "🎂 생일 축하", title: "생일 축하 모임", query: "birthday cake candles", placeName: "강남 디저트 카페", capacity: 10, greeting: "생일을 함께 축하해요! 케이크와 선물, 웃음 가득한 시간 보내요." },
  { category: "🏃 동호회 모임", title: "주말 러닝 크루", query: "running group park", placeName: "한강공원 여의도", capacity: 20, greeting: "같이 달리면 더 즐거워요! 주말 아침 러닝 함께해요." },
  { category: "🍱 소풍/피크닉", title: "가을 소풍 데이", query: "picnic food blanket", placeName: "올림픽공원 나들이터", capacity: 25, greeting: "맛있는 도시락 싸들고 소풍 가요! 날씨 좋을 때 만나요." },
  { category: "⛺ 캠핑", title: "초보 캠핑 함께해요", query: "camping tent night", placeName: "가평 오토캠핑장", capacity: 8, greeting: "처음 캠핑이라도 괜찮아요! 장비 같이 나눠 써요." },
  { category: "🥾 등산/트레킹", title: "주말 등산 모임", query: "hiking mountain trail", placeName: "북한산 백운대", capacity: 15, greeting: "상쾌한 공기 마시며 등산해요! 초보도 환영합니다." },
  { category: "🎬 영화 감상", title: "영화 같이 보기", query: "movie theater seats", placeName: "CGV 용산아이파크몰", capacity: 6, greeting: "좋은 영화와 좋은 사람들! 같이 보고 감상 나눠요." },
  { category: "🎲 보드게임", title: "보드게임 카페 모임", query: "board game cafe", placeName: "홍대 보드게임 카페", capacity: 12, greeting: "게임으로 시작되는 즐거운 시간! 룰 설명해드려요." },
  { category: "☕ 브런치/카페", title: "주말 브런치 모임", query: "brunch cafe food", placeName: "성수 카페거리", capacity: 8, greeting: "느긋한 주말 아침, 맛있는 브런치 먹으러 만나요." },
  { category: "⚽ 운동/스포츠", title: "풋살 동호회", query: "soccer game field", placeName: "잠실 풋살장", capacity: 14, greeting: "땀 흘리며 즐기는 풋살! 실력 무관하게 함께해요." },
  { category: "🎨 전시회/공연", title: "전시회 함께 관람", query: "art exhibition gallery", placeName: "서울시립미술관", capacity: 10, greeting: "좋은 전시와 좋은 대화! 함께 관람하고 이야기해요." },
  { category: "🏖️ 당일치기", title: "당일치기 여행", query: "beach sea day", placeName: "강릉 경포대", capacity: 20, greeting: "아침에 출발해 저녁에 돌아오는 당일치기! 가벼운 마음으로." },
  { category: "📚 독서모임", title: "독서 모임 3기", query: "books coffee reading", placeName: "을지로 책방골목", capacity: 8, greeting: "같은 책, 다른 이야기! 독후감 나누는 시간이에요." },
];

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

  for (const s of SAMPLES) {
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
