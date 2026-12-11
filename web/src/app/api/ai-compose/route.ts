import { connection, NextRequest, NextResponse } from "next/server";
import { AI_CATEGORIES, AI_IMAGE_STYLES, AI_STYLES } from "@/lib/ai-styles";
import { CARD_KINDS } from "@/lib/cards";

// 빌드 타임 프리렌더 방지
export const maxDuration = 60;

// AI 원클릭 작성 — 한 줄 설명을 LLM이 구조화 JSON으로 변환.
// kind=invitation: 초대장 폼 프리필용 / kind=notice: 공지 제목·본문용
// POST /api/ai-compose {text, kind} → {ok, data}

const CF_MODEL = "@cf/meta/llama-3.3-70b-instruct-fp8-fast";
const OR_MODELS = [
  "nvidia/nemotron-3-ultra-550b-a55b:free",
  "google/gemma-4-31b-it:free",
  "google/gemma-4-26b-a4b-it:free",
  "nvidia/nemotron-3.5-super-vl:free",
];

const MAX_TEXT = 300;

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
          max_tokens: 900,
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

// 모델 출력에서 JSON 객체만 추출 — 코드펜스/설명문 제거
function extractJson(raw: string): Record<string, unknown> | null {
  const fenced = raw.match(/```(?:json)?\s*([\s\S]*?)```/);
  const candidate = fenced ? fenced[1] : raw;
  const start = candidate.indexOf("{");
  const end = candidate.lastIndexOf("}");
  if (start < 0 || end <= start) return null;
  try {
    const parsed = JSON.parse(candidate.slice(start, end + 1));
    return parsed && typeof parsed === "object" && !Array.isArray(parsed)
      ? (parsed as Record<string, unknown>)
      : null;
  } catch {
    return null;
  }
}

function str(v: unknown, max = 200): string | null {
  if (typeof v !== "string") return null;
  const s = v.trim().slice(0, max);
  return s || null;
}

function num(v: unknown): number | null {
  const n = typeof v === "number" ? v : Number(v);
  return Number.isFinite(n) && n > 0 ? Math.round(n) : null;
}

// datetime-local 형식(YYYY-MM-DDTHH:mm)만 허용 — 과거/형식 불량은 null
function dtLocal(v: unknown): string | null {
  const s = str(v, 30);
  if (!s) return null;
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})/);
  if (!m) return null;
  const iso = `${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}`;
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return null;
  return iso;
}

function cleanCategory(v: unknown): string {
  const s = str(v, 30);
  return s && AI_CATEGORIES.includes(s) ? s : AI_CATEGORIES[0];
}

function buildCardKindPrompt(
  cardKind: string,
  text: string,
  today: string,
): string {
  const meta = CARD_KINDS.find((k) => k.id === cardKind);
  const label = meta?.label ?? cardKind;
  const mood = meta?.mood ?? "따뜻하고 진심 어린 분위기";
  return [
    `You write Korean greeting card messages for a ${label} card.`,
    "Output ONLY a JSON object:",
    '{"messages": string[], "theme": string, "image_style": "illustration"|"photo", "image_scene": string}',
    "Rules:",
    `- Card kind: ${label} — ${mood}`,
    "- messages: EXACTLY 5 different Korean card messages, 2-4 sentences each, 80-300 chars per message",
    "- Each message must be a complete heartfelt letter-style message — NEVER a short throwaway like '잘가', '고마워' alone; include specific emotions, memories or virtues toward the recipient",
    "- Vary the tone across the 5: (1) 정중·격식 있는 존댓말, (2) 따뜻하고 부드러운 톤, (3) 차분하고 진심 어린 톤, (4) 긴 호흡의 회고와 다짐, (5) 밝고 경쾌하되 성의 있는 톤",
    "- If a user note is provided, weave its facts naturally into each message; do not invent names",
    "- theme: EXACTLY one of: " + AI_STYLES.map((s) => s.value).join(", "),
    "- image_style: 'illustration' for illustrated cards, 'photo' for realistic photo cards",
    "- image_scene: ONE English visual scene for the card image, 3-6 words of concrete subjects that match the card kind AND the user note when present (e.g. 'handwritten letter with dried flowers', 'farewell train window sunset'); no punctuation, no text/words in the scene",
    "- No markdown, no explanation",
    `- Today is ${today}`,
    text ? `User note: ${text}` : "User note: (none — write general messages)",
  ].join("\n");
}

function buildPrompt(
  text: string,
  kind: string,
  today: string,
  cardKind?: string,
): string {
  if (kind === "card") {
    if (cardKind) return buildCardKindPrompt(cardKind, text, today);
    return [
      "You convert a Korean one-line greeting request into a greeting card JSON for an app.",
      "Output ONLY a JSON object:",
      '{"kind": "thanks"|"celebrate"|"farewell"|"again", "recipient": string|null, "sender": string|null, "message": string, "theme": string, "image_style": "illustration"|"photo"}',
      "Rules:",
      "- kind: thanks=감사/고마움 인사, celebrate=축하(합격·승진·결혼·생일 등), farewell=작별/퇴사/이별 인사, again=다시 만나요/재회 인사",
      "- recipient: person being greeted if mentioned, else null",
      "- sender: sender name if mentioned, else null",
      "- message: warm polished Korean card message, 2-4 sentences, max 300 chars; keep the user's facts, do not invent names",
      "- theme: EXACTLY one of: " + AI_STYLES.map((s) => s.value).join(", "),
      "- image_style: 'illustration' for illustrated cards, 'photo' for realistic photo cards",
      "- No markdown, no explanation",
      `- Today is ${today}`,
      `Input: ${text}`,
    ].join("\n");
  }
  if (kind === "notice") {
    return [
      "You rewrite a Korean notice/announcement request into a structured JSON for a meetup invitation app.",
      'Output ONLY a JSON object: {"title": string, "body": string}',
      "Rules:",
      "- title: max 30 chars, optional but preferred (e.g. 장소 변경 안내)",
      "- body: polite Korean announcement, 1-3 sentences, max 300 chars",
      "- Keep facts from the input; do not invent specifics",
      "- No markdown, no explanation",
      `- Today is ${today}`,
      `Input: ${text}`,
    ].join("\n");
  }
  return [
    "You convert a Korean one-line meetup description into a JSON object for an invitation form.",
    "Output ONLY a JSON object with these keys (use null when unknown):",
    '{"title": string, "event_at": string|null, "capacity": number|null,',
    ' "place_name": string|null, "place_address": string|null,',
    ' "category": string, "description": string, "photo_context": string}',
    "Rules:",
    "- title: short Korean title, max 30 chars",
    "- event_at: 'YYYY-MM-DDTHH:mm' 24h local time; resolve relative dates (내일/다음주 토요일) using today",
    "- capacity: headcount if mentioned, else null",
    "- place_name: venue name if mentioned, else null",
    "- place_address: general area if mentioned, else null",
    "- category: EXACTLY one of: " + AI_CATEGORIES.join(", "),
    "- description: warm Korean invitation greeting, 2-3 sentences, max 300 chars",
    "- photo_context: 2-5 English keywords describing the scene for photo search",
    "- No markdown, no explanation",
    `- Today is ${today}`,
    `Input: ${text}`,
  ].join("\n");
}

export async function POST(req: NextRequest) {
  await connection();
  const body = (await req.json().catch(() => null)) as {
    text?: string;
    kind?: string;
    card_kind?: string;
  } | null;

  const text = (typeof body?.text === "string" ? body.text : "")
    .trim()
    .slice(0, MAX_TEXT);
  const kind =
    body?.kind === "notice"
      ? "notice"
      : body?.kind === "card"
        ? "card"
        : "invitation";
  // 카드 추천은 card_kind만으로도 동작 — text는 선택적 힌트
  const requestedCardKind =
    kind === "card" && CARD_KINDS.some((k) => k.id === body?.card_kind)
      ? (body!.card_kind as string)
      : null;
  if (!text && !requestedCardKind) {
    return NextResponse.json({ ok: false, reason: "invalid" });
  }

  const today = new Date().toLocaleDateString("sv-SE", {
    timeZone: "Asia/Seoul",
  });
  const prompt = buildPrompt(text, kind, today, requestedCardKind ?? undefined);
  const raw = (await cfText(prompt)) ?? (await openRouterText(prompt));
  const json = raw ? extractJson(raw) : null;
  if (!json) {
    return NextResponse.json({ ok: false, reason: "llm" });
  }

  if (kind === "notice") {
    const title = str(json.title, 80);
    const noticeBody = str(json.body, 1000);
    if (!noticeBody) {
      return NextResponse.json({ ok: false, reason: "llm" });
    }
    return NextResponse.json({ ok: true, data: { title, body: noticeBody } });
  }

  if (kind === "card") {
    const cardKind =
      requestedCardKind ??
      (CARD_KINDS.some((k) => k.id === json.kind)
        ? (json.kind as string)
        : "thanks");
    const cardMessage = str(json.message, 600);
    // card_kind 지정 시 messages[5] 후보 반환 — 첫 번째를 message로도 제공
    const messages = Array.isArray(json.messages)
      ? json.messages
          .map((m) => str(m, 400))
          .filter((m): m is string => !!m)
          .slice(0, 5)
      : [];
    if (messages.length === 0 && !cardMessage) {
      return NextResponse.json({ ok: false, reason: "llm" });
    }
    const theme = AI_STYLES.some((s) => s.value === json.theme)
      ? (json.theme as string)
      : "warm";
    const imageStyle = AI_IMAGE_STYLES.some((s) => s.value === json.image_style)
      ? (json.image_style as string)
      : "illustration";
    return NextResponse.json({
      ok: true,
      data: {
        kind: cardKind,
        recipient: str(json.recipient, 60),
        sender: str(json.sender, 60),
        message: cardMessage ?? messages[0],
        messages: messages.length > 0 ? messages : [cardMessage!],
        theme,
        image_style: imageStyle,
        image_scene: str(json.image_scene, 120),
      },
    });
  }

  const description = str(json.description, 600);
  if (!description) {
    return NextResponse.json({ ok: false, reason: "llm" });
  }
  return NextResponse.json({
    ok: true,
    data: {
      title: str(json.title, 80),
      event_at: dtLocal(json.event_at),
      capacity: num(json.capacity),
      place_name: str(json.place_name, 120),
      place_address: str(json.place_address, 200),
      category: cleanCategory(json.category),
      description,
      photo_context: str(json.photo_context, 120),
    },
  });
}
