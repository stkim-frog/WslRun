import { NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";

// AI 장소 이미지 생성 — Gemini 이미지 모델로 초대장용 배경 이미지를 만들고
// place-images 버킷에 업로드해 public URL 반환.
// 키: GEMINI_API_KEY (Vercel env). 미설정 시 503.

const IMAGE_BUCKET = "place-images";
const GEMINI_MODEL = "gemini-2.5-flash-image";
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

  const apiKey = process.env.GEMINI_API_KEY;
  if (!apiKey) {
    return NextResponse.json({ ok: false, reason: "unavailable" });
  }

  const phrase = (typeof body?.phrase === "string" ? body.phrase : "")
    .trim()
    .slice(0, MAX_PHRASE);
  const title = (typeof body?.title === "string" ? body.title : "")
    .trim()
    .slice(0, MAX_TITLE);

  const prompt = [
    `Vertical 3:4 ${themeDesc} for an offline meetup invitation.`,
    phrase ? `Scene: ${phrase}.` : "",
    title ? `Context: a gathering called "${title}".` : "",
    "No text, no letters, no words, no watermark, no logo.",
  ]
    .filter(Boolean)
    .join(" ");

  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: {
            responseModalities: ["TEXT", "IMAGE"],
            imageConfig: { aspectRatio: "3:4" },
          },
        }),
      },
    );

    if (!res.ok) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }

    const data = (await res.json()) as {
      candidates?: Array<{
        content?: { parts?: Array<{ inlineData?: { mimeType?: string; data?: string } }> };
      }>;
    };
    const parts = data.candidates?.[0]?.content?.parts ?? [];
    const imagePart = parts.find((p) => p.inlineData?.data);
    const b64 = imagePart?.inlineData?.data;
    const mime = imagePart?.inlineData?.mimeType ?? "image/png";
    if (!b64) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }

    const bytes = Buffer.from(b64, "base64");
    const ext = mime.includes("jpeg") || mime.includes("jpg") ? "jpg" : "png";
    const path = `ai-${crypto.randomUUID()}.${ext}`;

    const supabase = createServiceClient();
    const { error: uploadError } = await supabase.storage
      .from(IMAGE_BUCKET)
      .upload(path, bytes, { contentType: mime, upsert: false });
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
