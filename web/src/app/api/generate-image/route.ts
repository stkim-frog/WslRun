import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { r2Delete, r2PublicUrl, r2Put } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// AI 장소 이미지 생성 — Cloudflare Workers AI(FLUX.1 schnell)로 초대장용
// 배경 이미지를 만들고 R2(wslrun-images)에 업로드해 public URL 반환.
// 키: CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_API_TOKEN (Vercel env). 미설정 시 503.

const CF_MODEL = "@cf/black-forest-labs/flux-1-schnell";
// 생성 체인: pool 미구축(<AI_IMAGE_POOL_TARGET)이면 OpenRouter FLUX 3.1
// Image(유료, high/1K)를 1순위로 사용해 고품질 pool 확보 → 실패 시
// Cloudflare Workers AI → Pollinations.ai(무료) 폴백.
// pool 구축 완료 후에는 무료 경로만 사용 (OpenRouter 호출 안 함).
const OR_MODEL = "black-forest-labs/flux-3-1-image";
// OpenRouter 유료 폴백 일일 호출 상한 — api-usage 버킷의 카운터로 관리.
// 환경변수 OPENROUTER_DAILY_LIMIT로 조정 (기본 30회/일).
const OR_DAILY_LIMIT = Math.max(
  0,
  parseInt(process.env.OPENROUTER_DAILY_LIMIT ?? "30", 10) || 30,
);
// AI 이미지 pool 구축 목표 — 이 수량 미만이면 OpenRouter 유료를 1순위로 사용해
// 고품질 이미지를 확보하고, 도달 후에는 무료 경로만 사용한다.
const POOL_TARGET = Math.max(
  1,
  parseInt(process.env.AI_IMAGE_POOL_TARGET ?? "2000", 10) || 2000,
);
const USAGE_BUCKET = "api-usage";
const USAGE_PATH = "openrouter-image-daily.json";
const MAX_PHRASE = 100;

const THEMES: Record<string, string> = {
  warm: "warm cozy flat illustration of a friendly offline gathering, soft orange and cream tones",
  minimal: "minimalist flat illustration with soft pastel colors and clean shapes",
  festive: "vibrant festive party illustration with confetti, balloons and warm lights",
  dreamy: "dreamy soft watercolor-style illustration, gentle and emotional mood",
  modern: "modern geometric illustration with bold shapes and a fresh color palette",
  vintage: "retro vintage poster illustration, muted warm colors, subtle grain texture",
  japanese: "japanese anime-style illustration, soft colors, clean delicate lines",
  oil: "oil painting style illustration, rich textured brushstrokes",
  line: "elegant minimalist single-line art illustration, thin clean strokes",
  cute: "cute cartoon character illustration, playful and friendly",
  neon: "neon cyberpunk-style illustration, glowing neon signs and lights, dark background with vivid neon colors",
  clay: "claymation stop-motion style illustration, handmade clay textures, soft studio lighting",
  pixel: "retro pixel art illustration, 16-bit game style, limited color palette",
  sketch: "hand-drawn pencil sketch illustration, soft graphite lines, minimalist",
  pop: "bold pop art illustration, vibrant contrasting colors, comic halftone dots",
  blueprint: "architectural blueprint style illustration, white line art on deep blue background",
  webtoon: "korean webtoon comic style illustration, clean bold lines, vibrant colors",
  render3d: "cute 3d rendered illustration, soft lighting, smooth clay-like textures",
  papercut: "paper cutout collage illustration, layered craft paper textures, warm tones",
  chalk: "chalkboard chalk art illustration, hand-drawn chalk strokes on dark green-black board",
};

// imageStyle=photo 선택 시 사용하는 실사 사진용 디스크립터.
// THEMES와 동일 키 — 화풍(분위기)은 유지하되 매체만 실사 사진으로 전환.
const PHOTO_THEMES: Record<string, string> = {
  warm: "warm candid photograph of friends at a cozy offline gathering, golden hour light, natural skin texture",
  minimal: "clean minimal photograph of a small meetup scene, soft daylight, uncluttered composition",
  festive: "vibrant festive party photograph with confetti, balloons and warm string lights",
  dreamy: "dreamy soft-focus photograph of an emotional gathering, gentle golden light, shallow depth of field",
  modern: "modern stylish photograph of a meetup, bold colors, fresh aesthetic",
  vintage: "retro vintage film photograph, muted warm tones, subtle grain texture",
  japanese: "japanese street-style photograph, soft natural light, clean composition",
  oil: "richly detailed photograph with warm painterly light, textured surfaces",
  line: "minimalist photograph with strong simple composition and soft shadows",
  cute: "cute playful photograph of a fun gathering, bright cheerful colors",
  neon: "neon-lit night photograph with glowing signs, cinematic urban mood",
  clay: "warm photograph of handmade clay crafts on a table, soft studio light",
  pixel: "playful photograph of colorful retro toys and games on a table",
  sketch: "black and white documentary photograph, candid street-style moment",
  pop: "bold colorful photograph with high contrast and graphic composition",
  blueprint: "photograph of an industrial loft venue with exposed brick and pipes",
  webtoon: "vibrant photograph of a lively korean hangout scene, bold colors",
  render3d: "sleek modern photograph with soft studio lighting and glossy surfaces",
  papercut: "warm photograph of a handmade paper-craft themed gathering",
  chalk: "cozy photograph of a cafe corner with a handwritten chalkboard menu",
};

// FLUX는 한글을 거의 이해하지 못하므로 한글 키워드를 영어 장면 힌트로 변환.
// 앞쪽(구체적 음식/장소)이 먼저 매칭되도록 정렬 — '삼겹살'이 '고기'보다 우선.
const KO_EN_HINTS: [string, string][] = [
  // ── 음식 ──
  ["삼겹살", "samgyeopsal korean bbq grilled pork on a tabletop grill"],
  ["치킨", "fried chicken feast"],
  ["피자", "pizza sharing"],
  ["떡볶이", "tteokbokki korean spicy rice cakes"],
  ["초밥", "sushi platter"],
  ["스시", "sushi platter"],
  ["횟집", "sashimi restaurant table"],
  ["사시미", "fresh sashimi slices"],
  ["파스타", "pasta dinner table"],
  ["스테이크", "steak dinner"],
  ["와인", "wine glasses and cheese board"],
  ["맥주", "beer mugs"],
  ["소주", "soju bottles and green glasses"],
  ["막걸리", "makgeolli rice wine bowls"],
  ["하이볼", "highball cocktails"],
  ["칵테일", "colorful cocktails on a bar"],
  ["위스키", "whiskey glasses"],
  ["사케", "sake bottles and cups"],
  ["전통주", "korean traditional liquor"],
  ["커피", "coffee cups on a table"],
  ["라떼", "latte art coffee"],
  ["아메리카노", "americano coffee"],
  ["카페모카", "cafe mocha"],
  ["핫초코", "hot chocolate with marshmallows"],
  ["밀크티", "bubble milk tea"],
  ["스무디", "fruit smoothies"],
  ["에이드", "fruit ade drinks"],
  ["케이크", "birthday cake with candles"],
  ["생일케이크", "birthday cake with candles"],
  ["디저트", "dessert plate"],
  ["아이스크림", "ice cream cones"],
  ["빙수", "korean shaved ice dessert"],
  ["와플", "waffles with syrup"],
  ["팬케이크", "fluffy pancakes with syrup"],
  ["도넛", "donuts"],
  ["마카롱", "macarons"],
  ["타르트", "fruit tart"],
  ["크루아상", "croissants"],
  ["베이글", "bagels with cream cheese"],
  ["초콜릿", "chocolate desserts"],
  ["과일", "fresh fruit platter"],
  ["샐러드", "fresh salad bowl"],
  ["샌드위치", "sandwiches"],
  ["버거", "burgers"],
  ["핫도그", "hot dogs"],
  ["국밥", "korean soup with rice"],
  ["김치찌개", "kimchi stew bubbling"],
  ["찌개", "korean stew pot"],
  ["전골", "korean hot pot"],
  ["삼계탕", "ginseng chicken soup"],
  ["냉면", "korean cold noodles"],
  ["비빔밥", "bibimbap bowl"],
  ["돈까스", "korean fried pork cutlet"],
  ["우동", "udon noodles"],
  ["라면", "instant noodles"],
  ["만두", "dumplings"],
  ["해산물", "fresh seafood platter"],
  ["꽃게", "steamed flower crab"],
  ["랍스터", "lobster dinner"],
  ["타코", "tacos"],
  ["감자튀김", "french fries"],
  ["팝콘", "popcorn"],
  ["치즈", "cheese board"],
  ["샐러드바", "salad bar table"],
  ["뷔페", "buffet table"],
  ["코스요리", "fine dining course meal"],
  ["한정판", "limited edition menu"],

  // ── 모임/행사 ──
  ["생일", "birthday celebration with balloons"],
  ["크리스마스", "christmas tree and ornaments"],
  ["연말연시", "year-end and new year celebration"],
  ["연말", "year-end celebration party"],
  ["새해", "new year celebration"],
  ["설날", "seollal lunar new year celebration"],
  ["추석", "chuseok harvest festival"],
  ["신년회", "new year company party"],
  ["송년회", "year-end company party"],
  ["환영회", "welcome party"],
  ["송별회", "farewell party"],
  ["졸업", "graduation celebration"],
  ["입학", "school entrance celebration"],
  ["기념일", "anniversary celebration"],
  ["결혼", "wedding celebration"],
  ["돌잔치", "first birthday party"],
  ["파티", "celebration party"],
  ["모임", "friendly group meetup"],
  ["동호회", "club hobby meetup gathering"],
  ["팀빌딩", "team building activity"],
  ["워크숍", "workshop gathering"],
  ["스터디", "study group meeting"],
  ["독서모임", "book club meeting"],
  ["러닝크루", "running club group"],
  ["회식", "company dinner gathering"],
  ["MT", "company retreat team building"],
  ["워크샵", "workshop gathering"],

  ["고기", "grilled meat dinner"],
  ["바비큐", "korean bbq grill"],
  ["브런치", "brunch table with coffee and toast"],
  ["피크닉", "picnic blanket in a park"],
  ["술자리", "drinks and snacks table"],
  ["혼술", "drinking alone with soju"],
  ["저녁", "evening dinner"],
  ["점심", "lunch gathering"],
  ["영화", "movie night with popcorn"],
  ["운동", "sports exercise activity"],
  ["스포츠", "sports activity"],
  ["공연", "live performance stage"],

  // ── 장소 ──
  ["한강", "han river night view"],
  ["남산", "namsan tower city night view"],
  ["유람선", "river cruise boat at night"],
  ["카페", "cozy cafe interior with coffee"],
  ["공원", "park picnic scene"],
  ["캠핑장", "campsite with tents"],
  ["펜션", "korean pension villa"],
  ["호텔", "hotel lobby or room"],
  ["레스토랑", "restaurant interior"],
  ["고깃집", "korean bbq restaurant"],
  ["이자카야", "izakaya japanese pub"],
  ["포차", "pojangmacha korean street pub"],
  ["선술집", "korean bar interior"],
  ["호프", "german style beer hall"],
  ["브런치카페", "brunch cafe"],
  ["베이커리", "bakery with fresh bread"],
  ["노래방", "noraebang karaoke room"],
  ["만화카페", "manhwa cafe with comics"],
  ["찜질방", "jjimjilbang korean sauna"],
  ["스키장", "ski resort slopes"],
  ["해변", "beach seaside"],
  ["해수욕장", "beach with umbrellas"],
  ["수족관", "aquarium with fish tanks"],
  ["미술관", "art museum gallery"],
  ["박물관", "museum exhibition hall"],
  ["전시회", "art exhibition"],
  ["공연장", "concert hall stage"],
  ["콘서트", "live concert stage with lights"],
  ["영화관", "movie theater"],
  ["풋살장", "futsal court"],
  ["루프탑", "rooftop terrace city view"],
  ["옥상", "rooftop party"],
  ["정원", "garden flowers"],
  ["시장", "traditional market street"],
  ["야시장", "night market stalls"],
  ["푸드트럭", "food truck"],
  ["푸드코트", "food court"],
  ["쇼핑몰", "shopping mall"],
  ["도서관", "library reading room"],
  ["스터디카페", "study cafe"],
  ["PC방", "pc bang gaming cafe"],
  ["리조트", "resort pool"],
  ["풀빌라", "private pool villa"],

  // ── 활동/취미 ──
  ["불꽃놀이", "fireworks night sky"],
  ["캠핑", "camping tents and campfire"],
  ["글램핑", "glamping luxury tents"],
  ["등산", "hiking trail in mountains"],
  ["트레킹", "trekking mountain path"],
  ["러닝", "running outdoors"],
  ["마라톤", "marathon runners"],
  ["자전거", "cycling bicycle ride"],
  ["라이딩", "bike riding"],
  ["스키", "skiing snow slope"],
  ["스노보드", "snowboarding"],
  ["썰매", "sledding in snow"],
  ["낚시", "fishing by the river"],
  ["클라이밍", "rock climbing gym"],
  ["요가", "yoga class"],
  ["필라테스", "pilates studio"],
  ["볼링", "bowling alley"],
  ["당구", "billiards pool table"],
  ["배드민턴", "badminton court"],
  ["테니스", "tennis court"],
  ["축구", "soccer football field"],
  ["풋살", "futsal indoor soccer"],
  ["농구", "basketball court"],
  ["골프", "golf course"],
  ["수영", "swimming pool"],
  ["드라이브", "car drive scenic road"],
  ["데이트", "romantic date"],
  ["소풍", "field trip picnic"],
  ["나들이", "day outing"],
  ["당일치기", "day trip"],
  ["여행", "travel trip"],
  ["보드게임", "board games on a table"],
  ["게임", "video games or board games"],
  ["영화감상", "movie watching"],
  ["노래", "singing karaoke"],
  ["댄스", "dance practice"],
  ["사진촬영", "photo shoot"],
  ["폴라로이드", "polaroid photos"],
  ["플리마켓", "flea market"],
  ["벼룩시장", "flea market"],

  // ── 분위기/소품/계절 ──
  ["불꽃", "fireworks sparks"],
  ["오너먼트", "christmas ornaments"],
  ["트리", "decorated tree"],
  ["산타", "santa claus"],
  ["눈사람", "snowman"],
  ["눈 오는", "snow falling"],
  ["눈 내리는", "snow falling"],
  ["첫눈", "first snow"],
  ["벚꽃", "cherry blossom trees"],
  ["단풍", "autumn maple leaves"],
  ["은행잎", "ginkgo leaves"],
  ["꽃", "beautiful flowers"],
  ["풍선", "balloons"],
  ["콘페티", "confetti celebration"],
  ["폭죽", "fireworks"],
  ["촛불", "candle light"],
  ["등불", "lantern lights"],
  ["랜턴", "paper lanterns"],
  ["모닥불", "campfire bonfire"],
  ["캠프파이어", "campfire"],
  ["일몰", "sunset sky"],
  ["야경", "city night view"],
  ["밤하늘", "starry night sky"],
  ["별이 빛나는", "starry night sky"],
  ["오로라", "aurora borealis"],
  ["네온", "neon signs"],
  ["네온사인", "neon signs"],
  ["조명장식", "string lights decoration"],
  ["화환", "flower wreath"],
  ["리본", "gift ribbons"],
  ["선물", "gift boxes"],
  ["편지", "handwritten letter"],
  ["엽서", "postcards"],
  ["감성", "emotional warm mood"],
  ["힐링", "healing calm mood"],
  ["따뜻한", "warm cozy atmosphere"],
  ["포근한", "cozy warm feeling"],
  ["봄", "spring season"],
  ["여름", "summer season"],
  ["가을", "autumn season"],
  ["겨울", "winter season"],
  ["장마", "rainy season"],
  ["폭우", "heavy rain"],
  ["맑은날", "sunny clear day"],
  ["흐린날", "cloudy day"],
  ["안개", "fog mist"],
  ["무지개", "rainbow"],
  ["석양", "sunset"],
  ["일출", "sunrise"],
];

function translateHints(phrase: string): string[] {
  const hints: string[] = [];
  for (const [ko, en] of KO_EN_HINTS) {
    if (phrase.includes(ko) && !hints.includes(en)) hints.push(en);
    // flux-1-schnell은 ~256 토큰만 읽고 뒤가 잘림 — 힌트는 6개로 제한
    if (hints.length >= 6) break;
  }
  // 매칭된 힌트가 없고 영어가 섞여 있으면 원문 유지, 전부 한글이면 힌트 없이 진행
  const hasLatin = /[a-zA-Z]/.test(phrase);
  if (hints.length === 0 && hasLatin) hints.push(phrase);
  return hints;
}

// Pollinations.ai — 무료 이미지 API (키 불필요, 공유 레이트리밋 있음)
async function pollinationsImageBytes(prompt: string): Promise<Buffer | null> {
  try {
    const url =
      `https://image.pollinations.ai/prompt/${encodeURIComponent(prompt)}` +
      `?width=720&height=1280&nologo=true&model=flux&seed=${Math.floor(Math.random() * 1e9)}`;
    const res = await fetch(url, {
      signal: AbortSignal.timeout(60_000),
    });
    if (!res.ok) return null;
    const ct = res.headers.get("content-type") ?? "";
    if (!ct.startsWith("image/")) return null;
    return Buffer.from(await res.arrayBuffer());
  } catch {
    return null;
  }
}

// OpenRouter 유료 호출 일일 상한 체크 — api-usage 버킷의 JSON 카운터.
// 날짜가 바뀌면 리셋. 동시 요청 시 근사치로 집계됨(비용 상한 용도로 충분).
async function openRouterQuotaLeft(
  supabase: ReturnType<typeof createServiceClient>,
): Promise<boolean> {
  if (OR_DAILY_LIMIT <= 0) return false;
  const today = new Date().toISOString().slice(0, 10);
  try {
    const { data, error } = await supabase.storage
      .from(USAGE_BUCKET)
      .download(USAGE_PATH);
    let count = 0;
    let date = "";
    if (!error && data) {
      const parsed = JSON.parse(await data.text()) as {
        date?: string;
        count?: number;
      };
      date = parsed.date ?? "";
      count = typeof parsed.count === "number" ? parsed.count : 0;
    }
    if (date !== today) {
      date = today;
      count = 0;
    }
    if (count >= OR_DAILY_LIMIT) return false;
    await supabase.storage.from(USAGE_BUCKET).upload(USAGE_PATH, JSON.stringify({
      date,
      count: count + 1,
    }), {
      contentType: "application/json",
      upsert: true,
    });
    return true;
  } catch {
    // 카운터 오류 시 과금 방지를 위해 차단
    return false;
  }
}

// ── AI 이미지 서버 캐시 ─────────────────────────────────────────────
// api-usage 버킷의 ai-image-index.json에 {sig → entry} 매니페스트 저장.
// 버킷 단위 = category|theme, sig = 버킷 + 번역 힌트 조합.
// - fresh=false: 정확 일치(sig) → 같은 버킷 내 키워드 유사 이미지 순으로 재사용
// - fresh=true ("다시 생성"): 정확 일치 제외, 유사 이미지 재사용 → 없으면 생성
// 이미지 파일 자체는 place-images/ai/ 아래 기존 경로 그대로 사용.

type CacheEntry = {
  bucket: string;
  hints: string[];
  phrase: string;
  url: string;
  path: string;
  // 생성 경로 — "paid"(OpenRouter 고품질) / "free"(CF·Pollinations).
  // 재사용 시 paid를 우선 선택해 pool 전체 품질을 유지한다.
  quality?: "paid" | "free";
  created: number;
  uses: number;
};

const IMAGE_INDEX_PATH = "ai-image-index.json";
const MAX_ENTRIES_PER_BUCKET = 15;

async function loadImageIndex(
  supabase: ReturnType<typeof createServiceClient>,
): Promise<Record<string, CacheEntry>> {
  try {
    const { data, error } = await supabase.storage
      .from(USAGE_BUCKET)
      .download(IMAGE_INDEX_PATH);
    if (error || !data) return {};
    const parsed = JSON.parse(await data.text()) as Record<
      string,
      CacheEntry
    >;
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}

async function saveImageIndex(
  supabase: ReturnType<typeof createServiceClient>,
  index: Record<string, CacheEntry>,
): Promise<void> {
  try {
    await supabase.storage.from(USAGE_BUCKET).upload(
      IMAGE_INDEX_PATH,
      JSON.stringify(index),
      { contentType: "application/json", upsert: true },
    );
  } catch {
    // 인덱스 저장 실패는 치명적이지 않음 — 다음 요청이 재생성으로 폴백
  }
}

function hintOverlap(a: string[], b: string[]): number {
  const set = new Set(b);
  return a.filter((h) => set.has(h)).length;
}

// 캐시 조회 — 히트 시 entry 반환, 미스 시 null.
// exclude: 클라이언트가 이미 표시 중인 이미지 URL (재생성 중복 방지)
function pickCachedImage(
  index: Record<string, CacheEntry>,
  args: {
    sig: string;
    bucket: string;
    hints: string[];
    fresh: boolean;
    exclude: Set<string>;
    publicUrl: (path: string) => string;
  },
): CacheEntry | null {
  const { sig, bucket, hints, fresh, exclude, publicUrl } = args;
  const avail = Object.values(index).filter(
    (e) => e.bucket === bucket && !exclude.has(publicUrl(e.path)),
  );
  if (avail.length === 0) return null;

  if (!fresh) {
    const exact = avail.filter((e) => {
      const k = `${e.bucket}::${[...e.hints].sort().join("|")}`;
      return k === sig;
    });
    // 정확 일치 시에도 paid 우선
    const paidExact = exact.filter((e) => e.quality === "paid");
    const pool = paidExact.length > 0 ? paidExact : exact;
    if (pool.length > 0) {
      return pool[Math.floor(Math.random() * pool.length)];
    }
  }

  // 유사 이미지: 키워드 힌트 겹침 수 내림차순, 최고 점수군에서 랜덤 선택.
  // 최고 점수군 내에서는 paid(유료 고품질) 항목을 우선한다.
  let best: CacheEntry[] = [];
  let bestScore = 0;
  for (const e of avail) {
    // fresh 재생성 시 같은 조합(sig)의 기존 이미지는 제외 — 새 이미지 필요
    if (fresh) {
      const k = `${e.bucket}::${[...e.hints].sort().join("|")}`;
      if (k === sig) continue;
    }
    const score = hintOverlap(hints, e.hints);
    if (score > bestScore) {
      bestScore = score;
      best = [e];
    } else if (score === bestScore && score > 0) {
      best.push(e);
    }
  }
  if (best.length === 0) return null;
  const paidBest = best.filter((e) => e.quality === "paid");
  const pickPool = paidBest.length > 0 ? paidBest : best;
  return pickPool[Math.floor(Math.random() * pickPool.length)];
}

// 버킷당 최대 개수 초과 시 가장 오래된 항목을 인덱스에서 제거하고
// 제거된 entry 목록을 반환한다 — 호출자가 Storage 파일도 함께 삭제해야
// 고아(orphan) 이미지가 누적되지 않는다.
function registerCachedImage(
  index: Record<string, CacheEntry>,
  entry: Omit<CacheEntry, "created" | "uses"> & { sig: string },
): CacheEntry[] {
  const { sig, ...rest } = entry;
  const prev = index[sig];
  index[sig] = {
    ...rest,
    created: Date.now(),
    uses: (prev?.uses ?? 0) + 1,
  };
  const evicted: CacheEntry[] = [];
  const bucketEntries = Object.entries(index).filter(
    ([, e]) => e.bucket === rest.bucket,
  );
  // 무료(free) 이미지만 버킷당 MAX_ENTRIES_PER_BUCKET으로 제한하고
  // 오래된 순으로 밀어낸다. 유료(paid) 이미지는 상한 없이 보존해
  // 고비용 이미지를 계속 재사용 가능 상태로 유지한다.
  const freeEntries = bucketEntries
    .filter(([, e]) => e.quality !== "paid")
    .sort((a, b) => a[1].created - b[1].created);
  if (freeEntries.length > MAX_ENTRIES_PER_BUCKET) {
    for (const [k, e] of freeEntries.slice(
      0,
      freeEntries.length - MAX_ENTRIES_PER_BUCKET,
    )) {
      delete index[k];
      evicted.push(e);
    }
  }
  return evicted;
}

// Cloudflare Workers AI(FLUX.1 schnell) — 무료 티어
async function cloudflareImageBytes(prompt: string): Promise<Buffer | null> {
  const accountId = process.env.CLOUDFLARE_ACCOUNT_ID;
  const apiToken = process.env.CLOUDFLARE_API_TOKEN;
  if (!accountId || !apiToken) return null;
  try {
    const res = await fetch(
      `https://api.cloudflare.com/client/v4/accounts/${accountId}/ai/run/${CF_MODEL}`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${apiToken}`,
        },
        body: JSON.stringify({ prompt, steps: 4 }),
      },
    );
    if (!res.ok) return null;
    const data = (await res.json()) as {
      result?: { image?: string };
      success?: boolean;
    };
    if (data.success && data.result?.image) {
      return Buffer.from(data.result.image, "base64");
    }
  } catch {
    // 실패 시 다음 경로로
  }
  return null;
}

// OpenRouter FLUX 3.1 Image — 유료. 일일 상한 초과/키 미설정/실패 시 null.
async function openRouterImageBytes(prompt: string): Promise<Buffer | null> {
  const orKey = process.env.OPENROUTER_API_KEY;
  if (!orKey) return null;
  if (!(await openRouterQuotaLeft(createServiceClient()))) return null;
  try {
    const res = await fetch("https://openrouter.ai/api/v1/images", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${orKey}`,
      },
      body: JSON.stringify({
        model: OR_MODEL,
        prompt,
        quality: "high",
        resolution: "1K",
        aspect_ratio: "9:16", // 초대장 세로형
        output_format: "jpeg",
        response_format: "b64_json",
        n: 1,
      }),
    });
    if (!res.ok) return null;
    const data = (await res.json()) as {
      data?: { b64_json?: string }[];
    };
    const b64 = data.data?.[0]?.b64_json;
    return typeof b64 === "string" ? Buffer.from(b64, "base64") : null;
  } catch {
    return null;
  }
}

// 이미지 바이트 생성.
// - pool 미구축(orFirst=true, 총 이미지 < POOL_TARGET): OpenRouter 유료를
//   1순위로 사용해 고품질 pool을 채우고, 실패 시 CF → Pollinations 폴백.
// - pool 구축 완료(orEnabled=false): 무료 경로만 사용, OpenRouter 호출 안 함.
// 모두 불가하면 null.
type GeneratedImage = { bytes: Buffer; paid: boolean };

async function generateImageBytes(
  prompt: string,
  opts: { orFirst: boolean; orEnabled: boolean },
): Promise<GeneratedImage | null> {
  if (opts.orEnabled && opts.orFirst) {
    const or = await openRouterImageBytes(prompt);
    if (or) return { bytes: or, paid: true };
  }

  const cf = await cloudflareImageBytes(prompt);
  if (cf) return { bytes: cf, paid: false };

  const polli = await pollinationsImageBytes(prompt);
  if (polli) return { bytes: polli, paid: false };

  if (opts.orEnabled && !opts.orFirst) {
    const or = await openRouterImageBytes(prompt);
    if (or) return { bytes: or, paid: true };
  }
  return null;
}

export async function POST(req: NextRequest) {
  await connection();
  const body = (await req.json().catch(() => null)) as {
    theme?: string;
    phrase?: string;
    title?: string;
    category?: string;
    fresh?: boolean;
    exclude?: unknown;
    imageStyle?: string;
    purpose?: string;
  } | null;

  const theme = typeof body?.theme === "string" ? body.theme : "";
  const themeDesc = THEMES[theme];
  if (!themeDesc) {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }
  // 이미지 매체 — "photo"면 실사 사진 디스크립터, 기본은 일러스트
  const imageStyle = body?.imageStyle === "photo" ? "photo" : "illustration";
  const mediaDesc =
    imageStyle === "photo" ? (PHOTO_THEMES[theme] ?? themeDesc) : themeDesc;

  const phrase = (typeof body?.phrase === "string" ? body.phrase : "")
    .trim()
    .slice(0, MAX_PHRASE);
  const category = (typeof body?.category === "string" ? body.category : "")
    .replace(/^[^\w가-힣]+/u, "")
    .trim()
    .slice(0, 30);
  const fresh = body?.fresh === true;
  const exclude = new Set(
    Array.isArray(body?.exclude)
      ? body.exclude.filter((u): u is string => typeof u === "string")
      : [],
  );

  const hints = translateHints(phrase);
  const scene = hints.join(", ");
  // schnell은 ~256 토큰 제한 + negative prompt 미지원 → 텍스트 금지 문구를
  // 앞쪽에 배치해 잘리지 않게 하고, title(한글)은 문자 렌더링 유발로 제외
  const noText =
    "absolutely no text, no letters, no words, no characters, no Chinese characters, no Korean writing, no typography, no signage, no watermark";
  // 용도 — 카드("greeting card")/초대장("offline meetup invitation") 문구 분기
  const purpose = body?.purpose === "card" ? "greeting card" : "offline meetup invitation";
  const prompt = [
    imageStyle === "photo"
      ? `${mediaDesc} for a ${purpose}, vertical portrait composition, photorealistic real-life photo, natural lighting, ${noText}`
      : `${mediaDesc} for a ${purpose}, vertical portrait composition, ${noText}`,
    scene ? `Scene: ${scene}.` : "",
  ]
    .filter(Boolean)
    .join(" ");

  const supabase = createServiceClient();
  const publicUrl = (path: string) => r2PublicUrl(path);
  const bucket = `${category}|${theme}|${imageStyle}`;
  const sig = `${bucket}::${[...hints].sort().join("|")}`;

  try {
    // 1) 서버 캐시 조회 — 히트 시 생성 API 호출 없이 기존 이미지 URL 반환
    const index = await loadImageIndex(supabase);
    const hit = pickCachedImage(index, {
      sig,
      bucket,
      hints,
      fresh,
      exclude,
      publicUrl,
    });
    if (hit) {
      hit.uses += 1;
      await saveImageIndex(supabase, index);
      return NextResponse.json({ ok: true, url: hit.url, cached: true });
    }

    // 2) 캐시 미스 — 생성 체인. pool 미구축(<POOL_TARGET)이면 유료 OR을
    // 1순위로 사용해 고품질 이미지를 확보하고, 구축 완료 후엔 무료만 사용.
    const poolSize = Object.keys(index).length;
    const orEnabled = poolSize < POOL_TARGET;
    const gen = await generateImageBytes(prompt, {
      orFirst: orEnabled,
      orEnabled,
    });
    if (!gen) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }
    const bytes = gen.bytes;

    const path = `ai/${crypto.randomUUID()}.jpg`;
    const uploaded = await r2Put(path, bytes, "image/jpeg");
    if (!uploaded) {
      return NextResponse.json({ ok: false, reason: "upload" });
    }

    const url = publicUrl(path);
    // 3) 캐시 인덱스 등록 — 실패해도 응답은 정상 반환.
    //    밀려난 항목의 Storage 파일도 삭제해 고아 이미지 방지.
    const evicted = registerCachedImage(index, {
      sig,
      bucket,
      hints,
      phrase,
      url,
      path,
      quality: gen.paid ? "paid" : "free",
    });
    await saveImageIndex(supabase, index);
    if (evicted.length > 0) {
      // 이미 초대장에 사용된 이미지는 삭제하면 안 됨 — 참조 여부 확인 후
      // 참조되지 않는 고아 파일만 삭제한다.
      const { data: usedRows } = await supabase
        .from("invitation")
        .select("place_image_url")
        .like("place_image_url", "%/ai/%");
      const usedUrls = new Set(
        (usedRows ?? [])
          .map((r) => r.place_image_url as string | null)
          .filter((u): u is string => typeof u === "string"),
      );
      const orphanPaths = evicted
        .filter((e) => !usedUrls.has(e.url))
        .map((e) => e.path);
      if (orphanPaths.length > 0) {
        void r2Delete(orphanPaths).catch(() => {});
      }
    }

    return NextResponse.json({ ok: true, url });
  } catch {
    return NextResponse.json({ ok: false, reason: "generate" });
  }
}
