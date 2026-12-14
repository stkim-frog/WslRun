"use client";

import { useRef, useState } from "react";
import { createInvitation } from "../actions";
import { RespKeyField } from "../create/resp-key-field";
import { exampleRank } from "@/lib/ai-styles";
import { useCurrentMonth } from "@/lib/use-current-month";

// 한줄초대 — 한 줄 설명 → AI가 초안 작성 → 수정 후 바로 생성
// /api/ai-compose(kind=invitation) → /api/pixabay-suggest(사진) → createInvitation FormData

type Draft = {
  title: string;
  event_at: string; // datetime-local 형식
  capacity: string;
  place_name: string;
  place_address: string;
  description: string;
};

const input =
  "w-full rounded-md border border-neutral-300 px-3 py-2.5 text-sm dark:border-neutral-700 dark:bg-neutral-800";
const label = "mb-1 block text-sm font-bold text-neutral-700 dark:text-neutral-300";

// 한 줄 입력 예시 — 카테고리 15종 커버, 탭하면 입력란에 채워짐 (가로 스크롤 칩)
const EXAMPLES = [
  "🎄 다음 주 토요일 저녁 크리스마스 이브 가족 모임, 강남 레스토랑 6명",
  "🍻 금요일 저녁 회사 팀 회식, 홍대 포차 12명",
  "🥂 12월 31일 밤 서울숲에서 연말 송년 파티, 친구들 15명",
  "🎂 이번 주 토요일 친구 생일파티, 강남역 카페 8명",
  "🏃 다음 달 첫째 주 토요일 오전 동호회 정기 러닝 모임, 10명",
  "🍱 이번 주말 가족과 한강공원 소풍, 돗자리와 도시락 준비, 4명",
  "⛺ 다음 달 첫째 주 금요일 강원도 오토캠핑 2박 3일, 6명",
  "🥾 이번 주일 오전 북한산 등산, 동호회 회원 8명",
  "🎬 금요일 밤 영화관에서 최신 영화 감상 모임, 강남 CGV 5명",
  "🎲 토요일 오후 홍대 보드게임 카페에서 보드게임 대회, 10명",
  "☕ 이번 주 수요일 오후 성수동 브런치 카페 모임, 4명",
  "⚽ 다음 주 토요일 오전 풋살 모임, 송파구 풋살장 10명",
  "🎨 이번 주말 전시회 관람 후 근처 카페, 미술 동호회 8명",
  "🏖️ 이번 주 토요일 경주 당일치기 여행, 단체 버스 투어 20명",
  "📚 매월 둘째 주 수요일 저녁 독서모임, 강남 독립서점 8명",
  "💍 다음 달 둘째 주 토요일 오후 웨딩홀에서 결혼식, 지인 50명",
  "👶 이번 주 토요일 호텔 연회장에서 아기 돌잔치, 가족 20명",
];

// AI 생성 이미지 화풍 선택지 — /api/generate-image THEMES 키
const AI_THEMES = [
  { key: "warm", label: "따뜻한 일러스트" },
  { key: "minimal", label: "미니멀 플랫" },
  { key: "dreamy", label: "감성 수채화" },
  { key: "festive", label: "화려한 축제" },
];

export function OnelineClient() {
  const month = useCurrentMonth();
  const [oneLiner, setOneLiner] = useState("");
  const [loading, setLoading] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [suggestions, setSuggestions] = useState<
    { id: number; thumb: string; full: string }[]
  >([]);
  const [suggestLoading, setSuggestLoading] = useState(false);
  const [imageUrl, setImageUrl] = useState<string | null>(null);
  const [imagePreview, setImagePreview] = useState<string | null>(null);
  const [uploading, setUploading] = useState(false);
  // AI 생성 이미지 — 1장 생성 + 다시 생성 (Pixabay 추천과 별도 섹션)
  const [photoCtx, setPhotoCtx] = useState("");
  const [draftCategory, setDraftCategory] = useState("");
  const [aiTheme, setAiTheme] = useState("warm");
  const [aiGenUrl, setAiGenUrl] = useState<string | null>(null);
  const [aiGenLoading, setAiGenLoading] = useState(false);
  const [showExamples, setShowExamples] = useState(false);
  // AI 이미지는 초안 최초 생성 시 1회만 자동 생성
  const aiAutoGenRef = useRef(false);

  function setField<K extends keyof Draft>(k: K, v: Draft[K]) {
    setDraft((d) => (d ? { ...d, [k]: v } : d));
  }

  // AI 초안 생성 → 사진 추천도 함께 조회
  async function runCompose() {
    const text = oneLiner.trim();
    if (!text || loading) return;
    setLoading(true);
    setMsg(null);
    try {
      const res = await fetch("/api/ai-compose", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text, kind: "invitation" }),
      });
      const d = (await res.json()) as {
        ok?: boolean;
        data?: {
          title?: string | null;
          event_at?: string | null;
          capacity?: number | null;
          place_name?: string | null;
          place_address?: string | null;
          description?: string;
          category?: string | null;
          photo_context?: string | null;
        };
      };
      const v = d?.data;
      if (!res.ok || !d?.ok || !v?.description) {
        setMsg("AI 작성에 실패했습니다. 다시 시도해주세요.");
        return;
      }
      setDraft({
        title: v.title ?? "",
        event_at: v.event_at ?? "",
        capacity: v.capacity != null ? String(v.capacity) : "",
        place_name: v.place_name ?? "",
        place_address: v.place_address ?? "",
        description: v.description,
      });
      const ctx = v.photo_context?.trim();
      setPhotoCtx(ctx ?? "");
      setDraftCategory(v.category ?? "");
      if (ctx) void loadSuggestions(ctx);
      // AI 생성 이미지는 최초 1회만 자동 생성 — 이후는 버튼으로 수동 생성
      if (!aiAutoGenRef.current) {
        aiAutoGenRef.current = true;
        void generateAiImage({
          phrase: ctx || text,
          category: v.category ?? "",
        });
      }
      setMsg("✨ AI가 초안을 작성했습니다 — 내용을 확인·수정 후 만들기를 눌러주세요.");
    } catch {
      setMsg("네트워크 오류로 AI 작성에 실패했습니다.");
    } finally {
      setLoading(false);
    }
  }

  async function loadSuggestions(context: string) {
    setSuggestLoading(true);
    try {
      const res = await fetch("/api/pixabay-suggest", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ context }),
      });
      const d = (await res.json()) as {
        ok?: boolean;
        photos?: { id: number; thumb: string; full: string }[];
      };
      if (d?.ok && Array.isArray(d.photos)) setSuggestions(d.photos);
    } catch {
      // 추천 실패는 무시 — 사진 없이 진행 가능
    } finally {
      setSuggestLoading(false);
    }
  }

  // 추천 사진 선택 — Pixabay URL → R2 pub-* 업로드 → ai_image_url로 사용
  async function pickPhoto(p: { full: string }) {
    if (uploading) return;
    setUploading(true);
    setMsg(null);
    try {
      const res = await fetch(p.full);
      if (!res.ok) throw new Error("fetch failed");
      const blob = await res.blob();
      const up = await fetch("/api/image-upload", {
        method: "POST",
        headers: {
          "Content-Type": blob.type || "image/jpeg",
          "x-upload-kind": "public",
        },
        body: blob,
      });
      const u = (await up.json()) as { ok?: boolean; url?: string };
      if (!up.ok || !u.ok || !u.url) throw new Error("upload failed");
      setImageUrl(u.url);
      setImagePreview(URL.createObjectURL(blob));
    } catch {
      setMsg("사진을 가져오지 못했습니다. 다시 시도해주세요.");
    } finally {
      setUploading(false);
    }
  }

  // AI 생성 이미지 — /api/generate-image. 생성 URL은 이미 R2 공개 URL이라
  // 재업로드 없이 ai_image_url로 바로 사용. 다시 생성 시 이전 이미지는 exclude.
  // 자동 선택하지 않고 섹션 하단에 표시 — 탭해야 선택됨.
  async function generateAiImage(opts?: { phrase?: string; category?: string }) {
    if (aiGenLoading) return;
    setAiGenLoading(true);
    setMsg(null);
    try {
      const res = await fetch("/api/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          theme: aiTheme,
          phrase:
            opts?.phrase ??
            (photoCtx || oneLiner.trim() || draft?.title || ""),
          category: opts?.category ?? draftCategory,
          imageStyle: "illustration",
          fresh: aiGenUrl != null,
          exclude: aiGenUrl ? [aiGenUrl] : [],
        }),
      });
      const d = (await res.json()) as { ok?: boolean; url?: string };
      if (!res.ok || !d?.ok || !d.url) {
        setMsg("AI 이미지 생성에 실패했습니다. 다시 시도해주세요.");
        return;
      }
      setAiGenUrl(d.url);
    } catch {
      setMsg("네트워크 오류로 AI 이미지 생성에 실패했습니다.");
    } finally {
      setAiGenLoading(false);
    }
  }

  function selectAiImage() {
    if (!aiGenUrl) return;
    setImageUrl(aiGenUrl);
    setImagePreview(aiGenUrl);
  }

  function valid(): boolean {
    if (!draft) return false;
    if (!draft.title.trim() || !draft.event_at || !draft.capacity.trim())
      return false;
    const cap = Number(draft.capacity);
    return Number.isInteger(cap) && cap > 0;
  }

  return (
    <div className="flex flex-1 flex-col gap-3">
      <div className="rounded-2xl bg-gradient-to-br from-yellow-300 to-amber-400 p-4 shadow-sm">
        <h1 className="text-lg font-extrabold text-neutral-900">
          ✨ 한줄초대
        </h1>
        <p className="mt-0.5 text-[12px] font-medium text-neutral-700">
          모임을 한 줄로 적으면 AI가 초대장을 작성해드립니다
        </p>
      </div>

      {/* 한 줄 입력 */}
      <div className="rounded-lg border border-neutral-200 p-3.5 dark:border-neutral-800">
        <div className="flex flex-col gap-2">
          <input
            value={oneLiner}
            onChange={(e) => setOneLiner(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                void runCompose();
              }
            }}
            placeholder="예: 토요일 저녁 강남에서 동료 회식"
            aria-label="한 줄 모임 설명"
            className={input}
          />
          <button
            type="button"
            onClick={() => void runCompose()}
            disabled={loading || !oneLiner.trim()}
            className="self-start rounded-md bg-yellow-400 px-4 py-2 text-xs font-bold text-neutral-900 disabled:opacity-50"
          >
            {loading ? "작성 중…" : "✨ AI 작성"}
          </button>
        </div>
        {msg && (
          <p className="mt-1.5 text-[11px] text-neutral-500 dark:text-neutral-400">
            {msg}
          </p>
        )}
      </div>

      {/* 예시 보기 버튼 — 탭하면 팝업으로 예시 목록 (카테고리 월별 순서 정렬) */}
      <button
        type="button"
        onClick={() => setShowExamples(true)}
        className="self-start rounded-md border border-neutral-200 bg-white px-3 py-1.5 text-[11px] font-bold text-neutral-600 transition hover:border-yellow-400 hover:text-neutral-900 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
      >
        💡 예시 {EXAMPLES.length}개 보기
      </button>

      {/* AI 초안 — 수정 가능 */}
      {draft && (
        <form action={createInvitation} className="flex flex-col gap-3">
          <RespKeyField />
          {imageUrl && <input type="hidden" name="ai_image_url" value={imageUrl} />}

          {imagePreview && (
            <div className="relative inline-block self-start">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={imagePreview}
                alt="초대장 사진"
                className="h-28 w-28 rounded-lg border border-neutral-200 object-cover"
              />
              <button
                type="button"
                onClick={() => {
                  setImageUrl(null);
                  setImagePreview(null);
                }}
                className="absolute -right-1.5 -top-1.5 flex h-5 w-5 items-center justify-center rounded-full bg-neutral-800 text-[10px] text-white"
                aria-label="사진 삭제"
              >
                ✕
              </button>
            </div>
          )}

          <div>
            <label className={label} htmlFor="ol-title">모임 이름 *</label>
            <input
              id="ol-title"
              name="title"
              required
              className={input}
              value={draft.title}
              onChange={(e) => setField("title", e.target.value)}
            />
          </div>
          <div>
            <label className={label} htmlFor="ol-event">일시 *</label>
            <input
              id="ol-event"
              name="event_at"
              type="datetime-local"
              required
              className={input}
              value={draft.event_at}
              onChange={(e) => setField("event_at", e.target.value)}
            />
          </div>
          <div>
            <label className={label} htmlFor="ol-cap">정원 *</label>
            <input
              id="ol-cap"
              name="capacity"
              type="number"
              min={1}
              required
              className={input}
              value={draft.capacity}
              onChange={(e) => setField("capacity", e.target.value)}
            />
          </div>
          <div>
            <label className={label} htmlFor="ol-place">장소</label>
            <input
              id="ol-place"
              name="place_name"
              className={input}
              value={draft.place_name}
              onChange={(e) => setField("place_name", e.target.value)}
            />
          </div>
          <div>
            <label className={label} htmlFor="ol-addr">주소</label>
            <input
              id="ol-addr"
              name="place_address"
              className={input}
              value={draft.place_address}
              onChange={(e) => setField("place_address", e.target.value)}
            />
          </div>
          <div>
            <label className={label} htmlFor="ol-desc">안내 메시지</label>
            <textarea
              id="ol-desc"
              name="description"
              rows={4}
              className={input}
              value={draft.description}
              onChange={(e) => setField("description", e.target.value)}
            />
          </div>

          {/* 사진 추천 — 선택 시 R2 업로드 후 ai_image_url로 제출 */}
          <div className="rounded-lg border border-yellow-200 bg-yellow-50/60 px-3 py-2.5 dark:border-yellow-900 dark:bg-yellow-950/30">
            <p className="mb-1.5 text-[12px] font-bold text-neutral-600 dark:text-neutral-300">
              🖼️ 실사사진 (선택)
            </p>
            {suggestLoading && suggestions.length === 0 && (
              <p className="text-[11px] text-neutral-400">
                사진을 고르는 중…
              </p>
            )}
            {suggestions.length > 0 && (
              <div className="flex gap-1.5 overflow-x-auto pb-1">
                {suggestions.map((p) => (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => void pickPhoto(p)}
                    disabled={uploading}
                    className="relative h-16 w-16 shrink-0 overflow-hidden rounded-md border-2 border-transparent transition hover:border-yellow-400 disabled:opacity-50"
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={p.thumb}
                      alt=""
                      loading="lazy"
                      className="h-full w-full object-cover"
                    />
                  </button>
                ))}
              </div>
            )}
            {!imageUrl && !suggestLoading && suggestions.length === 0 && (
              <p className="text-[11px] text-neutral-400">
                사진 없이 만들 수도 있습니다 — 카톡 공유 시 기본 이미지가 쓰입니다.
              </p>
            )}

            {/* AI 생성 이미지 — 1장 생성, 마음에 들면 유지/다시 생성 */}
            <div className="mt-2.5 border-t border-yellow-200/70 pt-2.5 dark:border-yellow-900">
              <p className="mb-1.5 text-[12px] font-bold text-neutral-600 dark:text-neutral-300">
                🎨 AI 생성 이미지
              </p>
              <div className="mb-1.5 flex gap-1">
                {AI_THEMES.map((t) => (
                  <button
                    key={t.key}
                    type="button"
                    onClick={() => setAiTheme(t.key)}
                    className={`rounded-full border px-2.5 py-1 text-[10.5px] font-medium transition ${
                      aiTheme === t.key
                        ? "border-yellow-400 bg-yellow-100 text-neutral-900 dark:bg-yellow-900/40 dark:text-yellow-200"
                        : "border-neutral-200 text-neutral-500 hover:border-yellow-300 dark:border-neutral-700 dark:text-neutral-400"
                    }`}
                  >
                    {t.label}
                  </button>
                ))}
              </div>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => void generateAiImage()}
                  disabled={aiGenLoading}
                  className="rounded-md bg-violet-500 px-3 py-1.5 text-[11px] font-bold text-white disabled:opacity-50"
                >
                  {aiGenLoading
                    ? "생성 중… (최대 1분)"
                    : aiGenUrl
                      ? "🔄 다시 생성"
                      : "✨ AI 이미지 만들기"}
                </button>
                {aiGenUrl && imageUrl === aiGenUrl && (
                  <span className="text-[11px] font-medium text-violet-600 dark:text-violet-300">
                    선택됨
                  </span>
                )}
              </div>
              {/* 생성된 AI 이미지 — 자동 선택되지 않고 하단에 표시, 탭하면 선택 */}
              {aiGenUrl && (
                <button
                  type="button"
                  onClick={selectAiImage}
                  className={`mt-2 block w-full overflow-hidden rounded-md border-2 transition ${
                    imageUrl === aiGenUrl
                      ? "border-violet-500"
                      : "border-transparent hover:border-violet-300"
                  }`}
                >
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={aiGenUrl}
                    alt="AI 생성 이미지"
                    className="h-32 w-full object-cover"
                  />
                  <span className="block bg-violet-50 px-2 py-1 text-center text-[10.5px] font-bold text-violet-700 dark:bg-violet-950/50 dark:text-violet-300">
                    {imageUrl === aiGenUrl ? "✓ 선택됨 — 탭하면 유지" : "탭해서 초대장 사진으로 선택"}
                  </span>
                </button>
              )}
            </div>
          </div>

          <div>
            <label className={label} htmlFor="post_event_action">
              모임 종료 후
            </label>
            <select
              id="post_event_action"
              name="post_event_action"
              defaultValue="keep"
              className={input}
            >
              <option value="keep">유지 — 그대로 보관</option>
              <option value="hide">비공개 — 링크 잠금</option>
              <option value="delete7">자동 삭제 — 종료 후 7일 뒤</option>
              <option value="delete30">자동 삭제 — 종료 후 30일 뒤</option>
            </select>
            <p className="mt-1 text-[11px] text-neutral-400">
              모임이 끝난 뒤 초대장을 어떻게 처리할지 선택합니다.
            </p>
          </div>

          <button
            type="submit"
            disabled={!valid() || uploading}
            className="w-full rounded-md bg-yellow-400 py-3 text-sm font-bold text-neutral-900 disabled:opacity-50"
          >
            {uploading ? "사진 업로드 중…" : "이대로 만들기"}
          </button>
          {!valid() && (
            <p className="text-center text-[11px] text-neutral-400">
              모임 이름·일시·정원(1 이상)을 확인해주세요.
            </p>
          )}
        </form>
      )}

      {/* 예시 팝업 — 탭하면 입력란에 채워지고 닫힘 */}
      {showExamples && (
        <div
          className="fixed inset-0 z-50 flex items-end justify-center bg-black/40 sm:items-center"
          onClick={() => setShowExamples(false)}
        >
          <div
            className="flex max-h-[70dvh] w-full max-w-md flex-col rounded-t-2xl bg-white p-4 sm:rounded-2xl dark:bg-neutral-900"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="mb-2 flex items-center justify-between">
              <p className="text-sm font-bold text-neutral-900 dark:text-neutral-100">
                💡 한 줄 예시
              </p>
              <button
                type="button"
                onClick={() => setShowExamples(false)}
                className="rounded-md px-2 py-1 text-xs text-neutral-500 hover:bg-neutral-100 dark:hover:bg-neutral-800"
              >
                닫기
              </button>
            </div>
            <div className="flex flex-col gap-1.5 overflow-y-auto">
              {[...EXAMPLES]
                .sort((a, b) => exampleRank(a, month) - exampleRank(b, month))
                .map((ex) => (
                  <button
                    key={ex}
                    type="button"
                    onClick={() => {
                      setOneLiner(ex);
                      setShowExamples(false);
                    }}
                    className="w-full rounded-md border border-neutral-200 bg-white px-3 py-2 text-left text-[11px] font-medium text-neutral-600 transition hover:border-yellow-400 hover:text-neutral-900 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
                  >
                    {ex}
                  </button>
                ))}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
