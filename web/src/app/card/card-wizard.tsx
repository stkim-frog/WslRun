"use client";

import { useRef, useState } from "react";
import Link from "next/link";
import { CARD_KINDS, type CardKind, type CardRecord } from "@/lib/cards";
import { CardShare } from "../c/[slug]/card-share";

const INK = "#3C1E1E";
const SUB = "#8A8A8E";

const KIND_PHRASE: Record<CardKind, string> = {
  thanks: "thank you greeting card, warm flowers and handwriting",
  celebrate: "celebration greeting card, confetti and party",
  farewell: "farewell greeting card, soft sunset and warm memories",
  again: "see you again greeting card, friendly wave and hope",
};

const EXAMPLES = [
  "팀장님께 그동안 도와주셔서 감사하다고 전하고 싶어",
  "친구가 자격증에 합격했대, 축하해주고 싶어",
  "퇴사하는 동료에게 아쉬움과 감사를 전하고 싶어",
];

const inputCls =
  "w-full rounded-lg border border-neutral-200 bg-white px-3 py-2 text-sm outline-none focus:border-rose-400 dark:border-neutral-700 dark:bg-neutral-900";
const labelCls = "mb-1 block text-xs font-bold";

// 한줄카드장 — 한 화면 완결: 한 줄 입력 → AI 초안 자동 채움 → 바로 수정 →
// 카드 만들기 → 같은 화면에서 카카오톡 공유 (수동 버튼)
export function CardWizard() {
  const [text, setText] = useState("");
  const [showInput, setShowInput] = useState(true);
  const [composing, setComposing] = useState(false);
  const [composeError, setComposeError] = useState<string | null>(null);

  const [kind, setKind] = useState<CardKind>("thanks");
  const [recipient, setRecipient] = useState("");
  const [sender, setSender] = useState("");
  const [message, setMessage] = useState("");
  const [theme, setTheme] = useState("warm");
  const [imageStyle, setImageStyle] = useState("illustration");
  const [imageUrl, setImageUrl] = useState<string | null>(null);
  const [imgLoading, setImgLoading] = useState(false);

  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);
  const [created, setCreated] = useState<{ card: CardRecord; url: string } | null>(null);
  const imgGenRef = useRef(0);

  const kindMeta = CARD_KINDS.find((k) => k.id === kind)!;

  async function generateImage(k: CardKind, t: string, is: string) {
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
          phrase: KIND_PHRASE[k].slice(0, 100),
          title: `${CARD_KINDS.find((x) => x.id === k)!.label} 카드`.slice(0, 60),
          category: CARD_KINDS.find((x) => x.id === k)!.label,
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

  async function compose() {
    const input = text.trim();
    if (!input || composing) return;
    setComposing(true);
    setComposeError(null);
    try {
      const res = await fetch("/api/ai-compose", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text: input, kind: "card" }),
      });
      const data = (await res.json()) as {
        ok?: boolean;
        data?: {
          kind?: string;
          recipient?: string | null;
          sender?: string | null;
          message?: string;
          theme?: string;
          image_style?: string;
        };
      };
      const d = data.data;
      if (!data.ok || !d?.message) {
        setComposeError("초안 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      const k = CARD_KINDS.some((x) => x.id === d.kind) ? (d.kind as CardKind) : "thanks";
      const t = d.theme || "warm";
      const is = d.image_style === "photo" ? "photo" : "illustration";
      setKind(k);
      setRecipient(d.recipient ?? "");
      setSender(d.sender ?? "");
      setMessage(d.message);
      setTheme(t);
      setImageStyle(is);
      setShowInput(false);
      void generateImage(k, t, is);
    } catch {
      setComposeError("초안 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setComposing(false);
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
          recipient: recipient.trim() || null,
          sender: sender.trim() || null,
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
      // 생성된 카드 레코드를 가져와 같은 화면에서 공유 UI 표시
      const cardRes = await fetch(
        `/api/cards/${encodeURIComponent(data.slug)}`,
      );
      const cardData = (await cardRes.json()) as { ok?: boolean; card?: CardRecord };
      if (!cardData.ok || !cardData.card) {
        setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      setCreated({ card: cardData.card, url: `${window.location.origin}${data.url}` });
    } catch {
      setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setCreating(false);
    }
  }

  function reset() {
    setCreated(null);
    setMessage("");
    setRecipient("");
    setSender("");
    setImageUrl(null);
    setShowInput(true);
    setText("");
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

        <div className="mt-4 flex gap-2">
          <Link
            href={created.url.replace(window.location.origin, "")}
            className="flex-1 rounded-xl border border-neutral-200 bg-white py-3 text-center text-sm font-bold text-neutral-700 transition active:scale-[0.98] dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-200"
          >
            카드 보기
          </Link>
          <button
            type="button"
            onClick={reset}
            className="flex-1 rounded-xl bg-rose-500 py-3 text-sm font-extrabold text-white transition active:scale-[0.98]"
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
        💌 한줄카드장
      </h1>
      <p className="mt-1 text-xs" style={{ color: SUB }}>
        한 줄만 적으면 AI가 인사 카드를 완성해드려요
      </p>

      <div className="mt-4 flex flex-1 flex-col gap-4">
        {/* 한 줄 입력 — 초안 생성 후 자동 접힘 */}
        {showInput ? (
          <div className="rounded-2xl border border-rose-200 bg-rose-50/60 p-3.5">
            <textarea
              value={text}
              onChange={(e) => setText(e.target.value)}
              rows={3}
              maxLength={300}
              placeholder="예: 퇴사하는 동료 지현님께 그동안 감사했다고 전하고 싶어"
              className="w-full resize-none rounded-lg border border-neutral-200 bg-white px-3 py-2 text-sm outline-none focus:border-rose-400 dark:border-neutral-700 dark:bg-neutral-900"
            />
            <div className="mt-2 flex flex-wrap gap-1.5">
              {EXAMPLES.map((ex) => (
                <button
                  key={ex}
                  type="button"
                  onClick={() => setText(ex)}
                  className="rounded-full border border-rose-200 bg-white px-2.5 py-1 text-[10.5px] font-semibold text-rose-600 transition hover:border-rose-300"
                >
                  {ex.length > 20 ? `${ex.slice(0, 20)}…` : ex}
                </button>
              ))}
            </div>
            <button
              type="button"
              onClick={() => void compose()}
              disabled={!text.trim() || composing}
              className="mt-2.5 w-full rounded-xl bg-rose-500 py-2.5 text-sm font-extrabold text-white transition active:scale-[0.98] disabled:opacity-40"
            >
              {composing ? "AI가 카드를 그리고 있어요…" : "✨ AI 초안 채우기"}
            </button>
            {composeError && (
              <p className="mt-2 text-xs text-red-500">{composeError}</p>
            )}
          </div>
        ) : (
          <button
            type="button"
            onClick={() => setShowInput(true)}
            className="flex items-center justify-between rounded-xl border border-neutral-200 bg-white px-3.5 py-2.5 text-left text-xs text-neutral-500 transition hover:border-rose-300 dark:border-neutral-700 dark:bg-neutral-900"
          >
            <span className="truncate">📝 {text}</span>
            <span className="ml-2 shrink-0 font-bold text-rose-500">수정</span>
          </button>
        )}

        {/* 카드 종류 */}
        <div className="flex gap-1.5">
          {CARD_KINDS.map((k) => (
            <button
              key={k.id}
              type="button"
              onClick={() => {
                setKind(k.id);
                void generateImage(k.id, theme, imageStyle);
              }}
              className={`flex flex-1 flex-col items-center gap-0.5 rounded-xl border py-2 transition ${
                kind === k.id
                  ? "border-rose-400 bg-rose-50"
                  : "border-neutral-200 bg-white hover:border-rose-300 dark:border-neutral-700 dark:bg-neutral-900"
              }`}
            >
              <span className="text-base">{k.emoji}</span>
              <span
                className={`text-[10px] font-bold ${
                  kind === k.id ? "text-rose-600" : "text-neutral-500"
                }`}
              >
                {k.label}
              </span>
            </button>
          ))}
        </div>

        {/* 받는 사람 / 보낸 사람 */}
        <div className="grid grid-cols-2 gap-2">
          <label className="flex flex-col gap-1">
            <span className={labelCls} style={{ color: SUB }}>
              받는 사람
            </span>
            <input
              value={recipient}
              onChange={(e) => setRecipient(e.target.value)}
              placeholder="예: 지현님"
              className={inputCls}
            />
          </label>
          <label className="flex flex-col gap-1">
            <span className={labelCls} style={{ color: SUB }}>
              보낸 사람
            </span>
            <input
              value={sender}
              onChange={(e) => setSender(e.target.value)}
              placeholder="예: 철수"
              className={inputCls}
            />
          </label>
        </div>

        {/* 메시지 */}
        <label className="flex flex-col gap-1">
          <span className={labelCls} style={{ color: SUB }}>
            전하고 싶은 말
          </span>
          <textarea
            value={message}
            onChange={(e) => setMessage(e.target.value)}
            rows={5}
            className={`${inputCls} resize-none`}
          />
        </label>

        {/* 카드 이미지 */}
        <div>
          <div className="mb-1.5 flex items-center justify-between">
            <span className="text-xs font-bold" style={{ color: SUB }}>
              카드 이미지
            </span>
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
                  : "✨ 이미지 만들기"}
            </button>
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
            <div className="flex aspect-[4/3] w-full items-center justify-center rounded-xl border border-dashed border-neutral-300 text-sm text-neutral-400 dark:border-neutral-700">
              이미지 없이도 만들 수 있어요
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
            onClick={() => void create()}
            disabled={!message.trim() || creating}
            className="w-full rounded-xl bg-rose-500 py-3 text-sm font-extrabold text-white transition active:scale-[0.98] disabled:opacity-50"
          >
            {creating ? "만드는 중…" : "💌 카드 만들기"}
          </button>
        </div>
      </div>
    </main>
  );
}
