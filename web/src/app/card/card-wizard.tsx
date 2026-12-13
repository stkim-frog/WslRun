"use client";

import { useEffect, useRef, useState } from "react";
import { CARD_KINDS, cardKindLabel, type CardKind, type CardRecord } from "@/lib/cards";
import { recordCardVisit } from "@/lib/card-registry";
import { CardShare } from "../c/[slug]/card-share";

const INK = "#3C1E1E";
const SUB = "#8A8A8E";

const KIND_PHRASE: Record<CardKind, string> = {
  thanks: "thank you greeting card, warm flowers and handwriting",
  celebrate: "celebration greeting card, confetti and party",
  farewell: "farewell greeting card, soft sunset and warm memories",
  again: "see you again greeting card, friendly wave and hope",
  birthday: "birthday greeting card, cake candles and balloons",
  holiday: "korean holiday greeting card, traditional dancheong and persimmon",
  love: "love greeting card, soft hearts and flowers",
  gift: "gift greeting card, present box and ribbon",
  sorry: "apology greeting card, humble and sincere",
  getwell: "get well greeting card, flowers and encouragement",
  wedding: "wedding greeting card, rings and bouquet",
  grad: "graduation greeting card, cap and diploma",
};

const inputCls =
  "w-full rounded-lg border border-neutral-200 bg-white px-3 py-2 text-sm outline-none focus:border-rose-400 dark:border-neutral-700 dark:bg-neutral-900";
const labelCls = "mb-1 block text-xs font-bold";

// 한줄카드 — 한 화면: 카드 종류 탭 → AI 인사말 5종 자동 추천 → 선택/다듬기 →
// [이미지 생성] → [카드 만들기] → 같은 화면 카드+카톡 공유 (수동 버튼)
export function CardWizard() {
  const [kind, setKind] = useState<CardKind>("thanks");
  const [composing, setComposing] = useState(false);
  const [composeError, setComposeError] = useState<string | null>(null);
  const [candidates, setCandidates] = useState<string[]>([]);

  const [message, setMessage] = useState("");
  const [theme, setTheme] = useState("warm");
  const [imageStyle, setImageStyle] = useState("illustration");
  // AI가 메시지/종류에 맞춰 만든 이미지 장면 설명 — generate-image phrase로 사용
  const [imageScene, setImageScene] = useState("");
  const [imageUrl, setImageUrl] = useState<string | null>(null);
  const [imgLoading, setImgLoading] = useState(false);
  // 실사 사진 후보 — /api/pixabay-suggest 결과 (R2 풀 URL)
  const [pixPhotos, setPixPhotos] = useState<
    { id: number; thumb: string; full: string }[]
  >([]);
  const [pixQuery, setPixQuery] = useState("");
  const [pixPage, setPixPage] = useState(1);
  const [pixLoading, setPixLoading] = useState(false);
  // 종류 칩 가로 스크롤 — 끝에 도달하기 전까지 우측 페이드로 '더 있음' 표시
  const [chipsAtEnd, setChipsAtEnd] = useState(false);

  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);
  const [noImageConfirm, setNoImageConfirm] = useState(false);
  const [created, setCreated] = useState<{ card: CardRecord; url: string } | null>(null);
  const imgGenRef = useRef(0);
  const composeRef = useRef(0);
  // 최초 진입 시 AI 이미지 1회 자동 생성 — 이후는 수동 버튼
  const imgAutoGenRef = useRef(false);

  const kindMeta = CARD_KINDS.find((k) => k.id === kind)!;

  // 최초 진입 시 기본 종류(감사 인사) 인사말 자동 추천 + 이미지 1회 자동 생성
  useEffect(() => {
    void recommend("thanks", "", true);
  }, []);

  async function generateImage(
    k: CardKind,
    t: string,
    is: string,
    scene?: string,
  ) {
    const genId = ++imgGenRef.current;
    setImgLoading(true);
    setImageUrl(null);
    try {
      const res = await fetch("/api/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          theme: t,
          imageStyle: is,
          phrase: ((scene ?? imageScene) || KIND_PHRASE[k]).slice(0, 100),
          title: `${CARD_KINDS.find((x) => x.id === k)!.label} 카드`.slice(0, 60),
          category: CARD_KINDS.find((x) => x.id === k)!.label,
          purpose: "card",
          fresh: true,
        }),
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      if (genId !== imgGenRef.current) return;
      if (data.ok && data.url) setImageUrl(data.url);
    } catch {
      // 이미지 실패해도 카드 생성은 가능
    } finally {
      if (genId === imgGenRef.current) setImgLoading(false);
    }
  }

  // 실사 사진 추천 — 종류+분위기/메시지를 Pixabay 검색어로 변환해 후보 반환.
  // more=true면 이전 검색어의 다음 페이지를 가져와 기존 후보에 병합.
  async function suggestPhotos(more = false) {
    if (pixLoading) return;
    setPixLoading(true);
    try {
      const res = await fetch("/api/pixabay-suggest", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          category: kindMeta.label,
          context: `${kindMeta.mood}. ${message.trim()}`.slice(0, 200),
          ...(more && pixQuery ? { query: pixQuery, page: pixPage + 1 } : {}),
        }),
      });
      const data = (await res.json()) as {
        ok?: boolean;
        query?: string;
        photos?: { id: number; thumb: string; full: string }[];
      };
      if (data.ok && data.photos?.length) {
        if (more) {
          setPixPhotos((prev) => {
            const seen = new Set(prev.map((p) => p.id));
            const merged = [
              ...prev,
              ...data.photos!.filter((p) => !seen.has(p.id)),
            ];
            return merged.slice(0, 72);
          });
          setPixPage((p) => p + 1);
        } else {
          setPixPhotos(data.photos);
          setPixQuery(data.query ?? "");
          setPixPage(1);
        }
      }
    } catch {
      // 추천 실패해도 카드 생성은 가능
    } finally {
      setPixLoading(false);
    }
  }

  // AI 인사말 추천 — 카드 종류에 맞는 문구 5종 + 화풍/이미지매체.
  // hint가 있으면(전하고 싶은 말 박스 내용) 그 내용을 참고해 맞춤 추천.
  async function recommend(k: CardKind, hint = "", autoImage = false) {
    const reqId = ++composeRef.current;
    setComposing(true);
    setComposeError(null);
    try {
      const res = await fetch("/api/ai-compose", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          kind: "card",
          card_kind: k,
          text: hint.trim(),
        }),
      });
      const data = (await res.json()) as {
        ok?: boolean;
        data?: {
          kind?: string;
          message?: string;
          messages?: string[];
          theme?: string;
          image_style?: string;
          image_scene?: string;
        };
      };
      if (reqId !== composeRef.current) return;
      const d = data.data;
      const msgs = (d?.messages ?? []).filter((m) => m.trim().length > 0);
      if (!data.ok || !d || (msgs.length === 0 && !d.message)) {
        setComposeError("인사말 추천에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      const nk = CARD_KINDS.some((x) => x.id === d.kind) ? (d.kind as CardKind) : k;
      setKind(nk);
      setCandidates(msgs.length > 0 ? msgs : [d.message!]);
      setMessage(msgs[0] ?? d.message!);
      setTheme(d.theme || "warm");
      setImageStyle(d.image_style === "photo" ? "photo" : "illustration");
      setImageScene(d.image_scene?.trim() ?? "");
      setImageUrl(null);
      setPixPhotos([]);
      setPixQuery("");
      setPixPage(1);
      // 최초 추천 완료 시에만 이미지 자동 생성 — kind/theme/style/scene을
      // 응답값으로 직접 전달 (state 반영 전이라 closure 값 사용)
      if (autoImage && !imgAutoGenRef.current) {
        imgAutoGenRef.current = true;
        void generateImage(
          nk,
          d.theme || "warm",
          d.image_style === "photo" ? "photo" : "illustration",
          d.image_scene?.trim() || undefined,
        );
      }
    } catch {
      if (reqId === composeRef.current) {
        setComposeError("인사말 추천에 실패했습니다. 잠시 후 다시 시도해주세요.");
      }
    } finally {
      if (reqId === composeRef.current) setComposing(false);
    }
  }

  async function create() {
    if (!message.trim() || creating) return;
    setCreating(true);
    setCreateError(null);
    try {
      const res = await fetch("/api/cards", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          kind,
          message: message.trim(),
          image_url: imageUrl,
          theme,
          image_style: imageStyle,
        }),
      });
      const data = (await res.json()) as { ok?: boolean; slug?: string; url?: string };
      if (!data.ok || !data.slug || !data.url) {
        setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      const cardRes = await fetch(
        `/api/cards/${encodeURIComponent(data.slug)}`,
      );
      const cardData = (await cardRes.json()) as { ok?: boolean; card?: CardRecord };
      if (!cardData.ok || !cardData.card) {
        setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      // 만든 카드 로컬 레지스트리 기록 — 목록 화면 '만든 카드'에 표시
      recordCardVisit(data.slug, cardKindLabel(cardData.card.kind), "made");
      setCreated({ card: cardData.card, url: `${window.location.origin}${data.url}` });
    } catch {
      setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setCreating(false);
    }
  }

  function reset() {
    setCreated(null);
    setKind("thanks");
    setCandidates([]);
    setMessage("");
    setImageUrl(null);
    setPixPhotos([]);
    setPixQuery("");
    setPixPage(1);
    setImageScene("");
    void recommend("thanks");
  }

  if (created) {
    return (
      <main className="mx-auto flex w-full max-w-md flex-1 flex-col bg-[#F7F7F9] px-5 pt-6 pb-10">
        <div className="rounded-3xl border border-neutral-200 bg-white p-5 text-center shadow-sm">
          <span className="text-3xl">{kindMeta.emoji}</span>
          <h2 className="mt-2 text-lg font-extrabold" style={{ color: INK }}>
            {kindMeta.label} 카드가 만들어졌어요
          </h2>
          {created.card.image_url && (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={created.card.image_url}
              alt={kindMeta.label}
              className="mt-3 aspect-[4/3] w-full rounded-2xl object-cover"
            />
          )}
          <p className="mt-3 whitespace-pre-wrap text-sm leading-relaxed text-neutral-700">
            {created.card.message}
          </p>
        </div>

        <CardShare card={created.card} shareUrl={created.url} />

        <div className="mt-4">
          <button
            type="button"
            onClick={reset}
            className="w-full rounded-xl bg-rose-500 py-3 text-sm font-extrabold text-white transition active:scale-[0.98]"
          >
            새 카드 만들기
          </button>
        </div>
      </main>
    );
  }

  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col bg-[#F7F7F9] px-5 pt-4 pb-28">
      <h1 className="pt-3 text-xl font-extrabold" style={{ color: INK }}>
        💌 한줄카드
      </h1>
      <p className="mt-1 text-xs" style={{ color: SUB }}>
        카드 종류를 고르면 AI가 어울리는 인사말 5가지를 추천해드려요
      </p>

      <div className="mt-4 flex flex-1 flex-col gap-4">
        {/* 카드 종류 — 탭하면 인사말 5종 자동 추천 */}
        <div>
          <div
            className="-mx-5 flex gap-1.5 overflow-x-auto px-5 pb-1"
            style={
              !chipsAtEnd
                ? {
                    maskImage:
                      "linear-gradient(to right, black 78%, transparent 97%)",
                    WebkitMaskImage:
                      "linear-gradient(to right, black 78%, transparent 97%)",
                  }
                : undefined
            }
            onScroll={(e) => {
              const el = e.currentTarget;
              setChipsAtEnd(
                el.scrollLeft + el.clientWidth >= el.scrollWidth - 8,
              );
            }}
          >
            {CARD_KINDS.map((k) => (
              <button
                key={k.id}
                type="button"
                onClick={() => {
                  setKind(k.id);
                  setCandidates([]);
                  setMessage("");
                  setImageUrl(null);
                  setPixPhotos([]);
                  setPixQuery("");
                  setPixPage(1);
                  setImageScene("");
                  void recommend(k.id);
                }}
                className={`flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full border px-3 py-2 transition ${
                  kind === k.id
                    ? "border-rose-400 bg-rose-50"
                    : "border-neutral-200 bg-white hover:border-rose-300 dark:border-neutral-700 dark:bg-neutral-900"
                }`}
              >
                <span className="text-sm">{k.emoji}</span>
                <span
                  className={`text-xs font-bold ${
                    kind === k.id ? "text-rose-600" : "text-neutral-600 dark:text-neutral-300"
                  }`}
                >
                  {k.label}
                </span>
              </button>
            ))}
          </div>
          <p className="mt-1.5 text-[11px]" style={{ color: SUB }}>
            {kindMeta.hint}
          </p>
        </div>

        {composing && (
          <p className="text-xs text-neutral-400">AI가 인사말을 쓰고 있어요…</p>
        )}
        {composeError && <p className="text-xs text-red-500">{composeError}</p>}

        {/* 인사말 후보 5종 — 탭하면 메시지 필드에 선택 */}
        {candidates.length > 0 && (
          <div>
            <p className="mb-1.5 text-xs font-bold" style={{ color: SUB }}>
              마음에 드는 인사말을 골라보세요
            </p>
            <div className="flex flex-col gap-1.5">
              {candidates.map((m, i) => {
                const sel = message === m;
                return (
                  <button
                    key={i}
                    type="button"
                    onClick={() => setMessage(m)}
                    className={`rounded-xl border px-3 py-2.5 text-left text-[13px] leading-relaxed transition ${
                      sel
                        ? "border-rose-400 bg-rose-50 font-semibold text-neutral-900 dark:bg-rose-950/40"
                        : "border-neutral-200 bg-white text-neutral-700 hover:border-rose-300 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
                    }`}
                  >
                    {m}
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* 메시지 — 박스 내용을 힌트로 AI 재추천 가능 */}
        <div className="flex flex-col gap-1">
          <div className="flex items-center justify-between">
            <span className={labelCls} style={{ color: SUB, marginBottom: 0 }}>
              전하고 싶은 말
            </span>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => setMessage("")}
                disabled={!message}
                className="text-xs font-bold text-neutral-400 disabled:opacity-40"
              >
                ↺ 다시쓰기
              </button>
              <button
                type="button"
                onClick={() => void recommend(kind, message)}
                disabled={composing}
                className="text-xs font-bold text-rose-500 disabled:opacity-50"
              >
                {composing ? "추천 중…" : "✨ AI 추천"}
              </button>
            </div>
          </div>
          <textarea
            value={message}
            onChange={(e) => setMessage(e.target.value)}
            rows={5}
            placeholder="후보를 고르거나 직접 써주세요 — 마음에 들면 그대로, 아니면 다듬어주세요"
            className={`${inputCls} resize-none`}
          />
          <p className="mt-1 text-[11px]" style={{ color: SUB }}>
            하고 싶은 내용을 적고 ✨ AI 추천을 누르면 그 내용을 참고해 인사말을 다시 추천해드려요
          </p>
        </div>

        {/* 카드 이미지 — [이미지 생성] 버튼으로만 생성 */}
        <div>
          <div className="mb-1.5 flex items-center justify-between">
            <span className="text-xs font-bold" style={{ color: SUB }}>
              카드 이미지
            </span>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => void suggestPhotos()}
                disabled={pixLoading}
                className="text-xs font-bold text-neutral-500 disabled:opacity-50 dark:text-neutral-400"
              >
                {pixLoading ? "검색 중…" : "🖼️ 실사"}
              </button>
              <button
                type="button"
                onClick={() => void generateImage(kind, theme, imageStyle)}
                disabled={imgLoading}
                className="text-xs font-bold text-rose-500 disabled:opacity-50"
              >
                {imgLoading
                  ? "생성 중…"
                  : imageUrl
                    ? "↻ 다시 만들기"
                    : "✨ 이미지 생성"}
              </button>
            </div>
          </div>
          {imgLoading ? (
            <div className="flex aspect-[4/3] w-full items-center justify-center rounded-xl border border-neutral-200 bg-neutral-100 text-sm text-neutral-400 dark:border-neutral-700">
              AI가 이미지를 그리고 있어요…
            </div>
          ) : imageUrl ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={imageUrl}
              alt={kindMeta.label}
              className="aspect-[4/3] w-full rounded-xl border border-neutral-200 object-cover"
            />
          ) : (
            <button
              type="button"
              onClick={() => void generateImage(kind, theme, imageStyle)}
              disabled={imgLoading}
              className="flex aspect-[4/3] w-full items-center justify-center rounded-xl border border-dashed border-neutral-300 text-sm text-neutral-400 transition hover:border-rose-300 hover:text-rose-400 dark:border-neutral-700"
            >
              ✨ 이미지 없이도 만들 수 있어요 — 탭하면 생성
            </button>
          )}
          {pixPhotos.length > 0 && (
            <div className="mt-2">
              <div className="mb-1 flex items-center justify-between">
                <p className="text-[11px]" style={{ color: SUB }}>
                  실사 사진 후보 — 탭하면 카드 이미지로 선택돼요
                </p>
                {pixQuery && (
                  <button
                    type="button"
                    onClick={() => void suggestPhotos(true)}
                    disabled={pixLoading}
                    className="text-[11px] font-bold text-rose-500 disabled:opacity-50"
                  >
                    {pixLoading ? "불러오는 중…" : "↻ 더 보기"}
                  </button>
                )}
              </div>
              <div className="flex gap-1.5 overflow-x-auto pb-1">
                {pixPhotos.map((p) => (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => setImageUrl(p.full)}
                    className={`h-16 w-16 shrink-0 overflow-hidden rounded-lg border-2 transition ${
                      imageUrl === p.full
                        ? "border-rose-400"
                        : "border-transparent hover:border-rose-300"
                    }`}
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={p.thumb}
                      alt=""
                      className="h-full w-full object-cover"
                    />
                  </button>
                ))}
              </div>
            </div>
          )}
        </div>

        {createError && <p className="text-xs text-red-500">{createError}</p>}
      </div>

      {/* 하단 만들기 버튼 */}
      <div className="fixed inset-x-0 bottom-0 z-10 border-t border-neutral-200 bg-white/95 px-5 py-3 backdrop-blur dark:border-neutral-800 dark:bg-neutral-950/95">
        <div className="mx-auto w-full max-w-md">
          <button
            type="button"
            onClick={() => {
              // 이미지가 없으면 카톡 공유 시 기본 이미지가 쓰인다고 안내
              if (imageUrl) void create();
              else setNoImageConfirm(true);
            }}
            disabled={!message.trim() || creating}
            className="w-full rounded-xl bg-rose-500 py-3 text-sm font-extrabold text-white transition active:scale-[0.98] disabled:opacity-50"
          >
            {creating ? "만드는 중…" : "💌 카드 만들기"}
          </button>
        </div>
      </div>

      {/* 이미지 없이 만들기 확인 팝업 */}
      {noImageConfirm && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
          onClick={() => setNoImageConfirm(false)}
        >
          <div
            className="w-full max-w-xs rounded-xl bg-white p-4 shadow-xl dark:bg-neutral-900"
            onClick={(e) => e.stopPropagation()}
          >
            <p className="mb-1 text-sm font-bold text-neutral-900 dark:text-neutral-100">
              카드 이미지 없음
            </p>
            <p className="mb-3 text-xs leading-relaxed text-neutral-500">
              이미지 없이 만들면 카카오톡으로 공유할 때 기본 이미지가 함께
              전송됩니다.
            </p>
            <div className="flex flex-col gap-2">
              <button
                type="button"
                onClick={() => {
                  setNoImageConfirm(false);
                  void create();
                }}
                className="rounded-md bg-rose-500 py-2 text-sm font-bold text-white"
              >
                이미지 없이 만들기
              </button>
              <button
                type="button"
                onClick={() => setNoImageConfirm(false)}
                className="py-1 text-xs text-neutral-400"
              >
                취소
              </button>
            </div>
          </div>
        </div>
      )}
    </main>
  );
}
