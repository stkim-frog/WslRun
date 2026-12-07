import { NextRequest, NextResponse } from "next/server";

// 1순위: Cloudflare Workers AI — 키: CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_API_TOKEN
const CF_MODEL = "@cf/meta/llama-3.1-8b-instruct";
// 2순위(폴백): OpenRouter — OPENROUTER_API_KEY (CF 실패/한도 초과 시)
const OR_MODEL = "openai/gpt-4o-mini";

const MAX_FIELD = 100;

const clean = (s: string) => s.trim().replace(/^["'“”]+|["'“”]+$/g, "");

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

// 모델 원문(JSON 배열 문자열)에서 인사말 목록 추출
function parseGreetingsFromContent(content: string): string[] {
  const match = content.match(/\[[\s\S]*\]/);
  if (!match) return [];
  try {
    const parsed = JSON.parse(match[0]) as unknown;
    return Array.isArray(parsed) ? toList(parsed) : [];
  } catch {
    return [];
  }
}

async function cfGreetings(prompt: string): Promise<string[] | null> {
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
        body: JSON.stringify({
          messages: [{ role: "user", content: prompt }],
          max_tokens: 400,
        }),
      },
    );
    if (!res.ok) return null;
    const data = (await res.json()) as {
      result?: {
        response?: unknown;
        choices?: { message?: { content?: string } }[];
      };
      success?: boolean;
    };
    if (!data.success) return null;

    // Workers AI instruct 모델 응답은 두 형태:
    // 1) result.choices[0].message.content — JSON 문자열
    // 2) result.response — string[] (분할 응답)
    const fromContent = parseGreetingsFromContent(
      data.result?.choices?.[0]?.message?.content ?? "",
    );
    if (fromContent.length > 0) return fromContent;
    const resp = data.result?.response;
    if (Array.isArray(resp)) {
      const list = toList(resp);
      if (list.length > 0) return list;
    }
    return null;
  } catch {
    return null;
  }
}

async function openRouterGreetings(prompt: string): Promise<string[] | null> {
  const apiKey = process.env.OPENROUTER_API_KEY;
  if (!apiKey) return null;
  try {
    const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${apiKey}`,
      },
      body: JSON.stringify({
        model: OR_MODEL,
        messages: [{ role: "user", content: prompt }],
        max_tokens: 400,
      }),
    });
    if (!res.ok) return null;
    const data = (await res.json()) as {
      choices?: { message?: { content?: string } }[];
    };
    const content = data.choices?.[0]?.message?.content ?? "";
    const list = parseGreetingsFromContent(content);
    return list.length > 0 ? list : null;
  } catch {
    return null;
  }
}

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
    // 1순위 Cloudflare → 실패 시 OpenRouter 폴백
    const greetings =
      (await cfGreetings(prompt)) ?? (await openRouterGreetings(prompt));

    if (!greetings || greetings.length === 0) {
      return NextResponse.json({ ok: false, reason: "generate" });
    }
    return NextResponse.json({ ok: true, greetings: greetings.slice(0, 3) });
  } catch {
    return NextResponse.json({ ok: false, reason: "error" });
  }
}
