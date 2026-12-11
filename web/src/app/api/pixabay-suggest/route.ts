import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { r2Put, r2PublicUrl } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 핸들러에서 await connection()으로 런타임 전용 표시

export const maxDuration = 60;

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

// ── Pixabay 사진 풀 ──────────────────────────────────────────────
// 추천에 사용된 Pixabay 사진을 R2 `pixabay-pool/`에 저장하고
// 인덱스(api-usage/pixabay-image-index.json)로 관리한다.
// Pixabay API/CDN 장애 시 저장된 풀 이미지를 대신 반환하고,
// cleanup-images는 인덱스 등록 경로를 참조로 보호해 삭제하지 않는다.
const USAGE_BUCKET = "api-usage";
const POOL_INDEX_PATH = "pixabay-image-index.json";
const POOL_PREFIX = "pixabay-pool/";
const MAX_POOL = 400;
const POOL_MAX_DIM = 1280;
const STORE_TIMEOUT_MS = 15_000;

type PoolEntry = {
  id: number;
  thumb: string;
  full: string;
  path: string;
  category: string;
  query: string;
  created: number;
  uses: number;
};
type PoolIndex = Record<string, PoolEntry>;

async function loadPoolIndex(): Promise<PoolIndex> {
  try {
    const supabase = createServiceClient();
    const { data, error } = await supabase.storage
      .from(USAGE_BUCKET)
      .download(POOL_INDEX_PATH);
    if (error || !data) return {};
    const parsed = JSON.parse(await data.text()) as PoolIndex;
    return parsed && typeof parsed === "object" ? parsed : {};
  } catch {
    return {};
  }
}

async function savePoolIndex(index: PoolIndex): Promise<void> {
  try {
    const supabase = createServiceClient();
    await supabase.storage.from(USAGE_BUCKET).upload(
      POOL_INDEX_PATH,
      JSON.stringify(index),
      { contentType: "application/json", upsert: true },
    );
  } catch {
    // 인덱스 저장 실패는 치명적이지 않음
  }
}

// 풀 상한 초과 시 오래된 항목을 인덱스에서 제거 — 파일은 참조가
// 끊기므로 cleanup-images cron이 고아로 정리한다.
function evictPool(index: PoolIndex): void {
  const keys = Object.keys(index);
  if (keys.length <= MAX_POOL) return;
  keys
    .sort((a, b) => index[a].created - index[b].created)
    .slice(0, keys.length - MAX_POOL)
    .forEach((k) => delete index[k]);
}

// Pixabay hit 1건 → R2 풀 이미지 확보. 저장 성공 시 R2 URL,
// 실패/미저장 시 원본 Pixabay URL로 폴백.
async function ensurePoolPhoto(
  hit: { id: number; previewURL: string; largeImageURL: string },
  category: string,
  query: string,
  index: PoolIndex,
): Promise<{ id: number; thumb: string; full: string }> {
  const key = String(hit.id);
  const existing = index[key];
  if (existing) {
    existing.uses += 1;
    return { id: hit.id, thumb: existing.thumb, full: existing.full };
  }
  try {
    const res = await fetch(hit.largeImageURL, {
      signal: AbortSignal.timeout(STORE_TIMEOUT_MS),
    });
    if (!res.ok) throw new Error(`fetch ${res.status}`);
    const raw = Buffer.from(await res.arrayBuffer());
    const sharp = (await import("sharp")).default;
    const processed = await sharp(raw)
      .rotate()
      .resize({
        width: POOL_MAX_DIM,
        height: POOL_MAX_DIM,
        fit: "inside",
        withoutEnlargement: true,
      })
      .jpeg({ quality: 80, mozjpeg: true })
      .toBuffer();
    const path = `${POOL_PREFIX}${hit.id}.jpg`;
    const ok = await r2Put(path, processed, "image/jpeg");
    if (!ok) throw new Error("r2 upload failed");
    const url = r2PublicUrl(path);
    index[key] = {
      id: hit.id,
      thumb: url,
      full: url,
      path,
      category,
      query,
      created: Date.now(),
      uses: 1,
    };
    return { id: hit.id, thumb: url, full: url };
  } catch {
    return { id: hit.id, thumb: hit.previewURL, full: hit.largeImageURL };
  }
}

// Pixabay 장애 시 — 저장된 풀에서 카테고리 일치 우선, 최대 12장 반환
function poolFallbackPhotos(
  index: PoolIndex,
  category: string,
): { id: number; thumb: string; full: string }[] {
  const entries = Object.values(index);
  // catKey는 '기타'를 ""로 정규화하지만 인덱스는 원본 카테고리("기타")를
  // 저장하므로 양쪽 표기를 동일 카테고리로 간주한다.
  const sameCat = entries.filter(
    (e) =>
      e.category === category ||
      (category === "" && e.category === "기타") ||
      (category === "기타" && e.category === ""),
  );
  const pool = sameCat.length > 0 ? sameCat : entries;
  // 최신순 정렬 후 셔플해 다양성 확보
  const sorted = pool.sort((a, b) => b.created - a.created);
  for (let i = sorted.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [sorted[i], sorted[j]] = [sorted[j], sorted[i]];
  }
  return sorted.slice(0, 12).map((e) => ({
    id: e.id,
    thumb: e.thumb,
    full: e.full,
  }));
}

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
    query?: string;
    page?: number;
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
  // '기타' 카테고리는 주제 정보가 없어 LLM 프롬프트/풀 매칭에서 제외
  const catKey = category === "기타" ? "" : category;

  const pixabayKey = process.env.PIXABAY_API_KEY;
  if (!pixabayKey) {
    return NextResponse.json({ ok: false, reason: "no_key" });
  }

  // 1) 검색어 결정 — body.query가 유효한 영어 검색어면 LLM 생략(더 보기용),
  //    아니면 LLM이 카테고리/컨텍스트를 Pixabay 검색어로 변환
  const presetQuery = cleanQuery(
    typeof body?.query === "string" ? body.query : "",
  );
  const page = Math.min(Math.max(Math.floor(body?.page ?? 1) || 1, 1), 50);

  let query = presetQuery && !/[가-힣]/.test(presetQuery) ? presetQuery : "";
  if (!query) {
    const prompt = [
      "You convert a Korean offline meetup description into ONE Pixabay photo search query.",
      "Rules:",
      "- Output ONLY the search query in English, 2-5 words, no punctuation or quotes",
      "- Prefer concrete visual subjects (food, place, activity, decor) over abstract moods",
      `- Meetup type: ${catKey || "general meetup"}`,
      context ? `- Vibe/context: ${context}` : "",
    ]
      .filter(Boolean)
      .join("\n");

    try {
      const raw =
        (await cfText(prompt)) ?? (await openRouterText(prompt));
      if (raw) query = cleanQuery(raw);
    } catch {
      // 폴백으로 진행
    }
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

  // 2) 저장된 풀 로드 — 추천 hit을 R2에 저장하고, Pixabay 장애 시 폴백으로 사용
  const poolIndex = await loadPoolIndex();
  const poolFallback = () => {
    const photos = poolFallbackPhotos(poolIndex, catKey);
    if (photos.length === 0) {
      return NextResponse.json({ ok: false, reason: "pixabay" });
    }
    return NextResponse.json({
      ok: true,
      query: "저장된 사진",
      photos,
      fallback: true,
    });
  };

  // 3) Pixabay 검색 — 사진만, 안전검색, 페이지당 24장 반환 (더 보기 지원)
  const PER_PAGE = 24;
  try {
    const url =
      "https://pixabay.com/api/" +
      `?key=${pixabayKey}&q=${encodeURIComponent(query)}` +
      `&image_type=photo&safesearch=true&per_page=${PER_PAGE}&page=${page}`;
    const res = await fetch(url, { cache: "no-store" });
    if (!res.ok) {
      return poolFallback();
    }
    const data = (await res.json()) as {
      hits?: {
        id: number;
        previewURL: string;
        largeImageURL: string;
      }[];
    };
    const hits = (data.hits ?? []).slice(0, PER_PAGE);
    // 각 hit을 R2 풀에 저장(또는 기존 항목 재사용) — 병렬 처리
    const photos = await Promise.all(
      // catKey('기타'→"")가 아닌 원본 category를 저장 — 풀 화면의
      // 카테고리 분류에 사용되므로 '기타'도 값으로 보존한다.
      hits.map((h) => ensurePoolPhoto(h, category || catKey, query, poolIndex)),
    );
    evictPool(poolIndex);
    await savePoolIndex(poolIndex);
    return NextResponse.json({ ok: true, query, photos });
  } catch {
    return poolFallback();
  }
}
