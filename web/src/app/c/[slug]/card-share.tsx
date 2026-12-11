"use client";

import { useEffect, useState } from "react";
import { cardKindEmoji, cardKindLabel, type CardRecord } from "@/lib/cards";
import { recordCardVisit } from "@/lib/card-registry";

// window.Kakao 전역 타입은 app/i/[id]/share-button.tsx의 declare global 재사용

const KAKAO_SDK_URL = "https://t1.kakaocdn.net/kakao_js_sdk/2.8.0/kakao.min.js";
const FALLBACK_IMAGE = "https://img.thinkthenrun.com/og-default.png";

// 인사 카드 공유 — 카카오톡 피드 공유 + 링크 복사
export function CardShare({
  card,
  shareUrl,
}: {
  card: CardRecord;
  shareUrl: string;
}) {
  const [ready, setReady] = useState(false);
  const [copied, setCopied] = useState(false);

  // 받은 카드 로컬 레지스트리 기록 — 목록 화면 '받은 카드'에 표시
  useEffect(() => {
    recordCardVisit(card.slug, cardKindLabel(card.kind), "received");
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [card.slug]);

  useEffect(() => {
    const key = process.env.NEXT_PUBLIC_KAKAO_JS_KEY;
    if (!key || typeof window === "undefined") return;
    const init = () => {
      if (!window.Kakao) return;
      if (!window.Kakao.isInitialized()) window.Kakao.init(key);
      setReady(true);
    };
    if (window.Kakao) {
      init();
      return;
    }
    const s = document.createElement("script");
    s.src = KAKAO_SDK_URL;
    s.onload = init;
    document.head.appendChild(s);
  }, []);

  const title = `${card.recipient ? `${card.recipient}님께 ` : ""}${cardKindLabel(card.kind)} 카드`;
  const description = card.message.slice(0, 100);

  function bump() {
    void fetch(`/api/cards/${encodeURIComponent(card.slug)}/share`, {
      method: "POST",
    }).catch(() => {});
  }

  function shareKakao() {
    bump();
    if (!window.Kakao?.isInitialized()) return;
    window.Kakao.Share.sendDefault({
      objectType: "feed",
      content: {
        title,
        description,
        imageUrl: card.image_url ?? FALLBACK_IMAGE,
        link: { mobileWebUrl: shareUrl, webUrl: shareUrl },
      },
      buttons: [
        {
          title: "카드 보러가기",
          link: { mobileWebUrl: shareUrl, webUrl: shareUrl },
        },
      ],
    });
  }

  async function copyLink() {
    bump();
    try {
      await navigator.clipboard.writeText(shareUrl);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      // 클립보드 실패 시 무시
    }
  }

  return (
    <div className="mt-6 flex flex-col gap-2">
      <button
        type="button"
        onClick={shareKakao}
        disabled={!ready}
        className="w-full rounded-xl bg-[#FEE500] py-3 text-sm font-extrabold text-neutral-900 transition active:scale-[0.98] disabled:opacity-50"
      >
        💬 카카오톡으로 보내기
      </button>
      <button
        type="button"
        onClick={() => void copyLink()}
        className="w-full rounded-xl border border-neutral-200 bg-white py-3 text-sm font-bold text-neutral-700 transition active:scale-[0.98] dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-200"
      >
        {copied ? "✅ 링크가 복사되었습니다" : "🔗 링크 복사"}
      </button>
      <p className="mt-1 text-center text-[11px] text-neutral-400">
        {cardKindEmoji(card.kind)} {cardKindLabel(card.kind)} 카드 · Gather
      </p>
    </div>
  );
}
