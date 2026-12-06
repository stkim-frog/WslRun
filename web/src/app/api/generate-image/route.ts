import { NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";

// AI 장소 이미지 생성 — Cloudflare Workers AI(FLUX.1 schnell)로 초대장용
// 배경 이미지를 만들고 place-images 버킷에 업로드해 public URL 반환.
// 키: CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_API_TOKEN (Vercel env). 미설정 시 503.

const IMAGE_BUCKET = "place-images";
const CF_MODEL = "@cf/black-forest-labs/flux-1-schnell";
const MAX_PHRASE = 100;
const MAX_TITLE = 60;

const THEMES: Record<string, string> = {
  warm: "warm cozy flat illustration of a friendly offline gathering, soft orange and cream tones",
  minimal: "minimalist flat illustration with soft pastel colors and clean shapes",
  festive: "vibrant festive party illustration with confetti, balloons and warm lights",
  dreamy: "dreamy soft watercolor-style illustration, gentle and emotional mood",
  modern: "modern geometric illustration with bold shapes and a fresh color palette",
};

// FLUX는 한글을 거의 이해하지 못하므로 한글 키워드를 영어 장면 힌트로 변환.
// 앞쪽(구체적 음식/장소)이 먼저 매칭되도록 정렬 — '삼겹살'이 '고기'보다 우선.
const KO_EN_HINTS: [string, string][] = [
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
  ["술자리", "drinks and snacks table"],
  ["케이크", "birthday cake with candles"],
  ["생일", "birthday celebration with balloons"],
  ["크리스마스", "christmas tree and ornaments"],
  ["불꽃놀이", "fireworks night sky"],
  ["캠핑", "camping tents and campfire"],
  ["등산", "hiking trail in mountains"],
  ["유람선", "river cruise boat at night"],
  ["한강", "han river night view"],
  ["남산", "namsan tower city night view"],
  ["카페", "cozy cafe interior with coffee"],
  ["브런치", "brunch table with coffee and toast"],
  ["디저트", "dessert plate"],
  ["보드게임", "board games on a table"],
  ["영화", "movie night with popcorn"],
  ["피크닉", "picnic blanket in a park"],
  ["공원", "park picnic scene"],
  ["바비큐", "korean bbq grill"],
  ["고기", "grilled meat dinner"],
  ["회식", "company dinner gathering"],
  ["연말", "year-end celebration party"],
  ["동호회", "club hobby meetup gathering"],
  ["모임", "friendly group meetup"],
  ["파티", "celebration party"],
  ["저녁", "evening dinner"],
  ["점심", "lunch gathering"],
];

function translatePhrase(phrase: string): string {
  const hints: string[] = [];
  for (const [ko, en] of KO_EN_HINTS) {
    if (phrase.includes(ko) && !hints.includes(en)) hints.push(en);
  }
  // 매칭된 힌트가 없고 영어가 섞여 있으면 원문 유지, 전부 한글이면 힌트 없이 진행
  const hasLatin = /[a-zA-Z]/.test(phrase);
  if (hints.length === 0 && hasLatin) hints.push(phrase);
  return hints.join(", ");
}

export async function POST(req: NextRequest) {
  const body = (await req.json().catch(() => null)) as {
    theme?: string;
    phrase?: string;
    title?: string;
  } | null;

  const theme = typeof body?.theme === "string" ? body.theme : "";
  const themeDesc = THEMES[theme];
  if (!themeDesc) {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }

  const accountId = process.env.CLOUDFLARE_ACCOUNT_ID;
  const apiToken = process.env.CLOUDFLARE_API_TOKEN;
  if (!accountId || !apiToken) {
    return NextResponse.json({ ok: false, reason: "unavailable" });
  }

  const phrase = (typeof body?.phrase === "string" ? body.phrase : "")
    .trim()
    .slice(0, MAX_PHRASE);
  const title = (typeof body?.title === "string" ? body.title : "")
    .trim()
    .slice(0, MAX_TITLE);

  const scene = translatePhrase(phrase);
  const prompt = [
    `${themeDesc} for an offline meetup invitation, vertical portrait composition`,
    scene ? `Scene: ${scene}.` : "",
    title ? `Context: a gathering called "${title}".` : "",
    "No text, no letters, no words, no watermark, no logo.",
  ]
    .filter(Boolean)
    .join(" ");

  try {
    const res = await fetch(
      `https://api.cloudflare.com/client/v4/accounts/${accountId}/ai/run/${CF_MODEL}`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${apiToken}`,
        },
        body: JSON.stringify({
          prompt,
          steps: 4,
        }),
      },
    );

    if (!res.ok) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }

    const data = (await res.json()) as {
      result?: { image?: string };
      success?: boolean;
    };
    const b64 = data.result?.image;
    if (!data.success || !b64) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }

    const bytes = Buffer.from(b64, "base64");
    const path = `ai/${crypto.randomUUID()}.jpg`;

    const supabase = createServiceClient();
    const { error: uploadError } = await supabase.storage
      .from(IMAGE_BUCKET)
      .upload(path, bytes, { contentType: "image/jpeg", upsert: false });
    if (uploadError) {
      return NextResponse.json({ ok: false, reason: "upload" });
    }

    return NextResponse.json({
      ok: true,
      url: supabase.storage.from(IMAGE_BUCKET).getPublicUrl(path).data
        .publicUrl,
    });
  } catch {
    return NextResponse.json({ ok: false, reason: "generate" });
  }
}
