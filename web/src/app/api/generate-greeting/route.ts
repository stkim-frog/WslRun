import { NextRequest, NextResponse } from "next/server";

// Workers AI 텍스트 모델 — 키: CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_API_TOKEN
const CF_MODEL = "@cf/meta/llama-3.1-8b-instruct";

const MAX_FIELD = 100;

export async function POST(req: NextRequest) {
  const body = (await req.json().catch(() => null)) as {
    category?: string;
    style?: string;
    phrase?: string;
  } | null;

  const category = (typeof body?.category === "string" ? body.category : "")
    .trim()
    .slice(0, MAX_FIELD);
  if (!category) {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }
  const style = (typeof body?.style === "string" ? body.style : "")
    .trim()
    .slice(0, MAX_FIELD);
  const phrase = (typeof body?.phrase === "string" ? body.phrase : "")
    .trim()
    .slice(0, MAX_FIELD);

  const accountId = process.env.CLOUDFLARE_ACCOUNT_ID;
  const apiToken = process.env.CLOUDFLARE_API_TOKEN;
  if (!accountId || !apiToken) {
    return NextResponse.json({ ok: false, reason: "unavailable" });
  }

  const prompt = [
    "당신은 오프라인 모임 초대장의 안내 인사말 작성가입니다.",
    "조건:",
    "- 한국어 존댓말, 따뜻하고 정중한 톤",
    "- 각 문구 1~2문장, 60자 이내",
    '- 출력 형식: [{"text":"인사말1"},{"text":"인사말2"},{"text":"인사말3"}] 만 출력 (다른 텍스트/마크다운 금지)',
    `- 모임 종류: ${category}`,
    style ? `- desired illustration style: ${style}` : "",
    phrase ? `- 분위기 키워드: ${phrase}` : "",
  ]
    .filter(Boolean)
    .join("\n");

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
          messages: [
            {
              role: "user",
              content: prompt,
            },
          ],
          max_tokens: 400,
        }),
      },
    );

    if (!res.ok) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }

    const data = (await res.json()) as {
      result?: {
        response?: unknown;
        choices?: { message?: { content?: string } }[];
      };
      success?: boolean;
    };
    if (!data.success) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }

    // Workers AI instruct 모델 응답은 두 형태:
    // 1) result.choices[0].message.content — JSON 문자열
    // 2) result.response — string[] (분할 응답)
    const clean = (s: string) => s.trim().replace(/^["'“”]+|["'“”]+$/g, "");
    let greetings: string[] = [];

    const toList = (arr: unknown[]) =>
      arr
        .map((item) => {
          if (typeof item === "string") return item;
          if (item && typeof item === "object") {
            const o = item as Record<string, unknown>;
            for (const k of ["text", "content", "message", "greeting"]) {
              if (typeof o[k] === "string") return o[k] as string;
            }
          }
          return "";
        })
        .map(clean)
        .filter((s) => s.length >= 5 && s.length <= 120);

    // 1) choices[0].message.content — 모델 원문(JSON 배열 문자열)
    const content = data.result?.choices?.[0]?.message?.content ?? "";
    const match = content.match(/\[[\s\S]*\]/);
    if (match) {
      try {
        const parsed = JSON.parse(match[0]) as unknown;
        if (Array.isArray(parsed)) greetings = toList(parsed);
      } catch {
        // 아래 fallback으로 진행
      }
    }

    // 2) result.response — string[] 형태의 분할 응답
    if (greetings.length === 0) {
      const resp = data.result?.response;
      if (Array.isArray(resp)) greetings = toList(resp);
    }

    greetings = greetings.slice(0, 3);
    if (greetings.length === 0) {
      return NextResponse.json({ ok: false, reason: "parse" });
    }

    return NextResponse.json({ ok: true, greetings });
  } catch {
    return NextResponse.json({ ok: false, reason: "error" });
  }
}
