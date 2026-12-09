import { connection, NextRequest, NextResponse } from "next/server";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// 1순위: Cloudflare Workers AI — 키: CLOUDFLARE_ACCOUNT_ID + CLOUDFLARE_API_TOKEN
const CF_MODEL = "@cf/meta/llama-3.3-70b-instruct-fp8-fast";
// 2순위(폴백): OpenRouter 무료 모델 — OPENROUTER_API_KEY (CF 실패/한도 초과 시)
// 순서대로 시도, rate-limit/실패 시 다음 모델로 폴백
const OR_MODELS = [
  "nvidia/nemotron-3-ultra-550b-a55b:free",
  "google/gemma-4-31b-it:free",
  "google/gemma-4-26b-a4b-it:free",
  "nvidia/nemotron-3.5-super-vl:free",
];
// reasoning 계열 무료 모델은 사고 과정 토큰을 쓰므로 여유 있게 설정
const OR_MAX_TOKENS = 1500;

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
    .filter((s) => s.length >= 5 && s.length <= 160);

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
          max_tokens: 800,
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
  for (const model of OR_MODELS) {
    try {
      const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${apiKey}`,
        },
        body: JSON.stringify({
          model,
          messages: [{ role: "user", content: prompt }],
          max_tokens: OR_MAX_TOKENS,
        }),
      });
      if (!res.ok) continue;
      const data = (await res.json()) as {
        choices?: { message?: { content?: string } }[];
      };
      const content = data.choices?.[0]?.message?.content ?? "";
      const list = parseGreetingsFromContent(content);
      if (list.length > 0) return list;
    } catch {
      // 다음 모델로 폴백
    }
  }
  return null;
}

export async function POST(req: NextRequest) {
  await connection();
  const body = (await req.json().catch(() => null)) as {
    category?: string;
    style?: string;
    phrase?: string;
    attempt?: number;
  } | null;

  const category = (typeof body?.category === "string" ? body.category : "")
    .trim()
    .slice(0, MAX_FIELD);
  if (!category) {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }
  // '기타' 카테고리는 주제 정보가 없어 인사말 프롬프트에서 제외
  const catKey =
    category.replace(/^[^\w가-힣]+/u, "") === "기타"
      ? "오프라인 모임"
      : category;
  const style = (typeof body?.style === "string" ? body.style : "")
    .trim()
    .slice(0, MAX_FIELD);
  const phrase = (typeof body?.phrase === "string" ? body.phrase : "")
    .trim()
    .slice(0, MAX_FIELD);
  const attempt =
    typeof body?.attempt === "number" && Number.isFinite(body.attempt)
      ? Math.max(0, Math.min(20, Math.floor(body.attempt)))
      : 0;

  const prompt = [
    "당신은 오프라인 모임 초대장의 안내 인사말 작성가입니다.",
    "조건:",
    "- 한국어 존댓말, 따뜻하고 정중한 톤",
    "- 각 문구는 2~3문장으로 구성된 완성된 안내 인사말, 80~140자 이내",
    "- 4개를 작성하되 톤과 표현을 서로 다르게 (정중한 안내형, 따뜻한 초대형, 활기찬 분위기형, 감성적인 초대형 등)",
    "- 각 문구의 첫 문장이 겹치지 않게 다양하게 작성",
    '- 출력 형식: [{"text":"인사말1"},{"text":"인사말2"},{"text":"인사말3"},{"text":"인사말4"}] 만 출력 (다른 텍스트/마크다운 금지)',
    `- 모임 종류: ${catKey}`,
    style ? `- desired illustration style: ${style}` : "",
    phrase ? `- 분위기 키워드: ${phrase}` : "",
    attempt > 0 ? `- 이전 추천과는 다른 새로운 표현으로 작성 (재생성 ${attempt}회차)` : "",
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
    return NextResponse.json({ ok: true, greetings: greetings.slice(0, 4) });
  } catch {
    return NextResponse.json({ ok: false, reason: "error" });
  }
}
