"use client";

import { useState } from "react";
import { createInvitation } from "../actions";
import { RespKeyField } from "../create/resp-key-field";

// 한줄초대장 — 한 줄 설명 → AI가 초안 작성 → 수정 후 바로 생성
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
];

export function OnelineClient() {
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
      if (ctx) void loadSuggestions(ctx);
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
          ✨ 한줄초대장
        </h1>
        <p className="mt-0.5 text-[12px] font-medium text-neutral-700">
          모임을 한 줄로 적으면 AI가 초대장을 작성해드립니다
        </p>
      </div>

      {/* 한 줄 입력 */}
      <div className="rounded-lg border border-neutral-200 p-3.5 dark:border-neutral-800">
        <div className="flex gap-2">
          <input
            value={oneLiner}
            onChange={(e) => setOneLiner(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                void runCompose();
              }
            }}
            placeholder="예: 다음 주 토요일 저녁 강남에서 회사 동료 10명 회식"
            aria-label="한 줄 모임 설명"
            className={input}
          />
          <button
            type="button"
            onClick={() => void runCompose()}
            disabled={loading || !oneLiner.trim()}
            className="shrink-0 rounded-md bg-yellow-400 px-3 py-2 text-xs font-bold text-neutral-900 disabled:opacity-50"
          >
            {loading ? "작성 중…" : "AI 작성"}
          </button>
        </div>
        {msg && (
          <p className="mt-1.5 text-[11px] text-neutral-500 dark:text-neutral-400">
            {msg}
          </p>
        )}
      </div>

      {/* 예시 칩 — 탭하면 입력란에 채워짐 (가로 스크롤) */}
      <div className="-mx-1 flex gap-1.5 overflow-x-auto px-1 pb-1">
        {EXAMPLES.map((ex) => (
          <button
            key={ex}
            type="button"
            onClick={() => setOneLiner(ex)}
            className="shrink-0 rounded-full border border-neutral-200 bg-white px-3 py-1.5 text-[11px] font-medium text-neutral-600 transition hover:border-yellow-400 hover:text-neutral-900 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
          >
            {ex}
          </button>
        ))}
      </div>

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
              🖼️ 초대장 사진 (선택)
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
    </div>
  );
}
