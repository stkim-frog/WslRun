import { connection, NextRequest, NextResponse } from "next/server";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

// AI 사진 추천 — 모임 테마+분위기(context)를 LLM이 Pixabay 검색용
// 영어 키워드로 변환한 뒤 Pixabay API를 호출해 후보 사진을 반환.
// 직접 만들기 화면에서 "수동 업로드보다 상단"의 추천 영역이 사용.
// POST /api/pixabay-suggest {category, context} → {ok, query, photos:[{id,thumb,full}]}

const CF_MODEL = "@cf/meta/llama-3.3-70b-instruct-fp8-fast";
const OR_MODELS = [
  "nvidia/nemotron-3-ultra-550b-a55b:free",
  "google/gemma-4-31b-it:free",
  "google/gemma-4-26b-a4b-it:free",
  "nvidia/nemotron-3.5-super-vl:free",
];

const MAX_FIELD = 200;

// LLM 텍스트 생성 — CF Workers AI → OpenRouter 폴백 (generate-greeting과 동일 체인)
async function cfText(prompt: string): Promise<string | null> {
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
          max_tokens: 60,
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
    const content = data.result?.choices?.[0]?.message?.content;
    if (typeof content === "string" && content.trim()) return content.trim();
    const resp = data.result?.response;
    if (Array.isArray(resp) && resp.every((x) => typeof x === "string")) {
      const joined = resp.join("").trim();
      if (joined) return joined;
    }
    return null;
  } catch {
    return null;
  }
}

async function openRouterText(prompt: string): Promise<string | null> {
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
          // reasoning 계열 모델은 사고 토큰을 먼저 쓰므로 여유 있게 설정
          max_tokens: 1200,
        }),
      });
      if (!res.ok) continue;
      const data = (await res.json()) as {
        choices?: { message?: { content?: string } }[];
      };
      const content = data.choices?.[0]?.message?.content?.trim();
      if (content) return content;
    } catch {
      // 다음 모델로 폴백
    }
  }
  return null;
}

// 모델 출력에서 검색 키워드만 추출 — 따옴표/설명 제거, 60자 이내
function cleanQuery(raw: string): string {
  const line = raw
    .split("\n")
    .map((l) => l.trim())
    .find((l) => l.length > 0) ?? "";
  return line
    .replace(/^["'“”`]+|["'“”`.]+$/g, "")
    .replace(/^(query|keywords?|검색어?)\s*[:：]?\s*/i, "")
    .slice(0, 60)
    .trim();
}

export async function POST(req: NextRequest) {
  await connection();
  const body = (await req.json().catch(() => null)) as {
    category?: string;
    context?: string;
  } | null;

  const category = (typeof body?.category === "string" ? body.category : "")
    .trim()
    .replace(/^[^\w가-힣]+/, "")
    .slice(0, MAX_FIELD);
  const context = (typeof body?.context === "string" ? body.context : "")
    .trim()
    .slice(0, MAX_FIELD);
  if (!category && !context) {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }

  const pixabayKey = process.env.PIXABAY_API_KEY;
  if (!pixabayKey) {
    return NextResponse.json({ ok: false, reason: "no_key" });
  }

  // 1) LLM → Pixabay 검색용 영어 키워드 (실패 시 카테고리/컨텍스트 원문 폴백)
  const prompt = [
    "You convert a Korean offline meetup description into ONE Pixabay photo search query.",
    "Rules:",
    "- Output ONLY the search query in English, 2-5 words, no punctuation or quotes",
    "- Prefer concrete visual subjects (food, place, activity, decor) over abstract moods",
    `- Meetup type: ${category || "general meetup"}`,
    context ? `- Vibe/context: ${context}` : "",
  ]
    .filter(Boolean)
    .join("\n");

  let query = "";
  try {
    const raw =
      (await cfText(prompt)) ?? (await openRouterText(prompt));
    if (raw) query = cleanQuery(raw);
  } catch {
    // 폴백으로 진행
  }
  if (!query) {
    // LLM 실패 폴백 — 한글 그대로 검색하면 Pixabay 결과가 0건이라
    // 오히려 이전 추천을 지우는 것보다 실패로 반환하는 게 나음
    return NextResponse.json({ ok: false, reason: "llm" });
  }
  // LLM이 한글을 그대로 반환한 경우도 동일 처리 (Pixabay는 영어 인덱스 중심)
  if (/[가-힣]/.test(query)) {
    return NextResponse.json({ ok: false, reason: "llm" });
  }

  // 2) Pixabay 검색 — 사진만, 안전검색, 상위 8장 반환
  try {
    const url =
      "https://pixabay.com/api/" +
      `?key=${pixabayKey}&q=${encodeURIComponent(query)}` +
      "&image_type=photo&safesearch=true&per_page=12";
    const res = await fetch(url, { cache: "no-store" });
    if (!res.ok) {
      return NextResponse.json({ ok: false, reason: "pixabay" });
    }
    const data = (await res.json()) as {
      hits?: {
        id: number;
        previewURL: string;
        largeImageURL: string;
      }[];
    };
    const photos = (data.hits ?? [])
      .slice(0, 8)
      .map((h) => ({
        id: h.id,
        thumb: h.previewURL,
        full: h.largeImageURL,
      }));
    return NextResponse.json({ ok: true, query, photos });
  } catch {
    return NextResponse.json({ ok: false, reason: "pixabay" });
  }
}
