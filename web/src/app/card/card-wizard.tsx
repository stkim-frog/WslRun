"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { AI_IMAGE_STYLES, AI_STYLES } from "@/lib/ai-styles";
import { CARD_KINDS, type CardKind } from "@/lib/cards";

const INK = "#3C1E1E";
const SUB = "#8A8A8E";
const STEPS = ["내용", "분위기", "확인"];

const KIND_PHRASE: Record<CardKind, string> = {
  thanks: "thank you greeting card, warm flowers and handwriting",
  celebrate: "celebration greeting card, confetti and party",
  farewell: "farewell greeting card, soft sunset and warm memories",
  again: "see you again greeting card, friendly wave and hope",
};

// 인사 카드 만들기 마법사 — 종류/내용 → 화풍·이미지 → 확인
export function CardWizard() {
  const router = useRouter();
  const [step, setStep] = useState(0);

  const [kind, setKind] = useState<CardKind>("thanks");
  const [recipient, setRecipient] = useState("");
  const [sender, setSender] = useState("");
  const [message, setMessage] = useState("");

  const [style, setStyle] = useState("warm");
  const [imageStyle, setImageStyle] = useState("illustration");
  const [imageUrl, setImageUrl] = useState<string | null>(null);
  const [imgLoading, setImgLoading] = useState(false);
  const [imgError, setImgError] = useState<string | null>(null);

  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);

  const kindMeta = CARD_KINDS.find((k) => k.id === kind)!;

  async function generateImage() {
    setImgLoading(true);
    setImgError(null);
    try {
      const res = await fetch("/api/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          theme: style,
          imageStyle,
          phrase: KIND_PHRASE[kind].slice(0, 100),
          title: `${kindMeta.label} 카드`.slice(0, 60),
          category: kindMeta.label,
          fresh: true,
        }),
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      if (!data.ok || !data.url) {
        setImgError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
      } else {
        setImageUrl(data.url);
      }
    } catch {
      setImgError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setImgLoading(false);
    }
  }

  async function create() {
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
          theme: style,
          image_style: imageStyle,
        }),
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      if (!data.ok || !data.url) {
        setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      router.push(data.url);
    } catch {
      setCreateError("카드 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setCreating(false);
    }
  }

  const canNext0 = message.trim().length > 0;

  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col bg-[#F7F7F9] px-5 pt-4 pb-28">
      <h1 className="pt-3 text-xl font-extrabold" style={{ color: INK }}>
        💌 카드 만들기
      </h1>
      <p className="mt-1 text-xs" style={{ color: SUB }}>
        모임 초대가 아닌, 마음을 전하는 인사 카드예요
      </p>

      {/* 단계 표시 */}
      <div className="mt-4 flex items-center px-1 text-sm">
        {STEPS.map((label, i) => (
          <div key={label} className="contents">
            {i > 0 && (
              <div
                className={`mx-2 h-0.5 flex-1 ${
                  i <= step ? "bg-yellow-500" : "bg-neutral-300 dark:bg-neutral-700"
                }`}
              />
            )}
            <span
              className={`whitespace-nowrap font-bold ${
                i === step
                  ? "text-neutral-900 dark:text-neutral-100"
                  : i < step
                    ? "text-yellow-600"
                    : "text-neutral-400"
              }`}
            >
              {i + 1}. {label}
            </span>
          </div>
        ))}
      </div>

      <div className="mt-4 flex-1">
        {step === 0 && (
          <div className="flex flex-col gap-4">
            {/* 카드 종류 */}
            <div>
              <p className="mb-2 text-sm font-bold" style={{ color: INK }}>
                어떤 카드를 만들까요?
              </p>
              <div className="grid grid-cols-2 gap-2">
                {CARD_KINDS.map((k) => (
                  <button
                    key={k.id}
                    type="button"
                    onClick={() => setKind(k.id)}
                    className={`rounded-xl border p-3 text-left transition ${
                      kind === k.id
                        ? "border-rose-400 bg-rose-50"
                        : "border-neutral-200 bg-white hover:border-rose-300 dark:border-neutral-700 dark:bg-neutral-900"
                    }`}
                  >
                    <span className="text-lg">{k.emoji}</span>
                    <span className="ml-1 text-sm font-extrabold" style={{ color: INK }}>
                      {k.label}
                    </span>
                    <span className="mt-1 block text-[11px] leading-snug" style={{ color: SUB }}>
                      {k.hint}
                    </span>
                  </button>
                ))}
              </div>
            </div>

            {/* 받는 사람 / 보낸 사람 */}
            <div className="grid grid-cols-2 gap-2">
              <label className="flex flex-col gap-1">
                <span className="text-xs font-bold" style={{ color: SUB }}>
                  받는 사람 (선택)
                </span>
                <input
                  value={recipient}
                  onChange={(e) => setRecipient(e.target.value)}
                  placeholder="예: 지현님"
                  className="rounded-lg border border-neutral-200 bg-white px-3 py-2 text-sm outline-none focus:border-yellow-500 dark:border-neutral-700 dark:bg-neutral-900"
                />
              </label>
              <label className="flex flex-col gap-1">
                <span className="text-xs font-bold" style={{ color: SUB }}>
                  보낸 사람 (선택)
                </span>
                <input
                  value={sender}
                  onChange={(e) => setSender(e.target.value)}
                  placeholder="예: 철수"
                  className="rounded-lg border border-neutral-200 bg-white px-3 py-2 text-sm outline-none focus:border-yellow-500 dark:border-neutral-700 dark:bg-neutral-900"
                />
              </label>
            </div>

            {/* 메시지 */}
            <label className="flex flex-col gap-1">
              <span className="text-xs font-bold" style={{ color: SUB }}>
                전하고 싶은 말 <span className="text-rose-500">*</span>
              </span>
              <textarea
                value={message}
                onChange={(e) => setMessage(e.target.value)}
                rows={5}
                placeholder={
                  kind === "thanks"
                    ? "그동안 정말 고마웠어요. 덕분에 큰 힘이 되었습니다."
                    : kind === "celebrate"
                      ? "축하해요! 정말 기쁜 소식이네요."
                      : kind === "farewell"
                        ? "아쉽지만 새로운 출발을 응원합니다."
                        : "언젠가 다시 만나요. 그때까지 잘 지내요."
                }
                className="resize-none rounded-lg border border-neutral-200 bg-white px-3 py-2 text-sm outline-none focus:border-yellow-500 dark:border-neutral-700 dark:bg-neutral-900"
              />
            </label>
          </div>
        )}

        {step === 1 && (
          <div className="flex flex-col gap-4">
            <div>
              <p className="mb-2 text-sm font-bold" style={{ color: INK }}>
                카드 분위기
              </p>
              <div className="flex gap-2 overflow-x-auto pb-1">
                {AI_STYLES.map((s) => (
                  <button
                    key={s.value}
                    type="button"
                    onClick={() => {
                      setStyle(s.value);
                      setImageUrl(null);
                    }}
                    className={`shrink-0 whitespace-nowrap rounded-full border px-3 py-1.5 text-xs ${
                      style === s.value
                        ? "border-rose-400 bg-rose-50 font-bold text-neutral-900 dark:bg-rose-950/40 dark:text-neutral-100"
                        : "border-neutral-200 bg-white text-neutral-600 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
                    }`}
                  >
                    {s.label}
                  </button>
                ))}
              </div>
            </div>

            <div>
              <p className="mb-2 text-sm font-bold" style={{ color: INK }}>
                이미지
              </p>
              <div className="flex gap-2">
                {AI_IMAGE_STYLES.map((s) => (
                  <button
                    key={s.value}
                    type="button"
                    onClick={() => {
                      setImageStyle(s.value);
                      setImageUrl(null);
                    }}
                    className={`flex-1 rounded-lg border px-3 py-2 text-sm ${
                      imageStyle === s.value
                        ? "border-rose-400 bg-rose-50 font-bold"
                        : "border-neutral-200 bg-white text-neutral-600 dark:border-neutral-700 dark:bg-neutral-900"
                    }`}
                  >
                    {s.label}
                  </button>
                ))}
              </div>
            </div>

            <button
              type="button"
              onClick={() => void generateImage()}
              disabled={imgLoading}
              className="rounded-xl bg-rose-400 py-3 text-sm font-extrabold text-white transition active:scale-[0.98] disabled:opacity-50"
            >
              {imgLoading
                ? "이미지 생성 중…"
                : imageUrl
                  ? "↻ 다른 이미지로 바꾸기"
                  : "✨ AI 이미지 만들기"}
            </button>
            {imgError && (
              <p className="text-xs text-red-500">{imgError}</p>
            )}
            {imageUrl && (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={imageUrl}
                alt="카드 이미지 미리보기"
                className="aspect-[4/3] w-full rounded-xl border border-neutral-200 object-cover"
              />
            )}
            <button
              type="button"
              onClick={() => setStep(2)}
              className="text-xs font-bold text-neutral-400 underline"
            >
              이미지 없이 만들기 →
            </button>
          </div>
        )}

        {step === 2 && (
          <div className="flex flex-col gap-4">
            {/* 카드 미리보기 */}
            <div className="overflow-hidden rounded-3xl border border-neutral-200 bg-white shadow-sm">
              {imageUrl && (
                // eslint-disable-next-line @next/next/no-img-element
                <img
                  src={imageUrl}
                  alt={kindMeta.label}
                  className="aspect-[4/3] w-full object-cover"
                />
              )}
              <div className="px-6 py-6">
                <span className="rounded-full bg-rose-50 px-3 py-1 text-xs font-extrabold text-rose-500">
                  {kindMeta.emoji} {kindMeta.label}
                </span>
                {recipient && (
                  <p className="mt-3 text-sm font-bold text-neutral-500">
                    To. {recipient}
                  </p>
                )}
                <p className="mt-2 whitespace-pre-wrap text-[15px] leading-relaxed text-neutral-800">
                  {message}
                </p>
                {sender && (
                  <p className="mt-4 text-right text-sm font-bold text-neutral-500">
                    From. {sender}
                  </p>
                )}
              </div>
            </div>
            {createError && (
              <p className="text-xs text-red-500">{createError}</p>
            )}
          </div>
        )}
      </div>

      {/* 하단 버튼 */}
      <div className="fixed inset-x-0 bottom-0 z-10 border-t border-neutral-200 bg-white/95 px-5 py-3 backdrop-blur dark:border-neutral-800 dark:bg-neutral-950/95">
        <div className="mx-auto flex w-full max-w-md gap-2">
          {step > 0 && (
            <button
              type="button"
              onClick={() => setStep(step - 1)}
              className="rounded-xl border border-neutral-200 px-5 py-3 text-sm font-bold text-neutral-600 dark:border-neutral-700 dark:text-neutral-300"
            >
              이전
            </button>
          )}
          {step < 2 ? (
            <button
              type="button"
              onClick={() => {
                if (step === 0 && !canNext0) return;
                setStep(step + 1);
              }}
              disabled={step === 0 && !canNext0}
              className="flex-1 rounded-xl bg-[#3C1E1E] py-3 text-sm font-extrabold text-white transition active:scale-[0.98] disabled:opacity-40"
            >
              {step === 0 ? "다음: 분위기" : "다음: 확인"}
            </button>
          ) : (
            <button
              type="button"
              onClick={() => void create()}
              disabled={creating}
              className="flex-1 rounded-xl bg-rose-500 py-3 text-sm font-extrabold text-white transition active:scale-[0.98] disabled:opacity-50"
            >
              {creating ? "만드는 중…" : "💌 카드 만들기"}
            </button>
          )}
        </div>
      </div>
    </main>
  );
}
