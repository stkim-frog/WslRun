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

  const prompt = [
    `${themeDesc} for an offline meetup invitation, vertical portrait composition`,
    phrase ? `Scene: ${phrase}.` : "",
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
