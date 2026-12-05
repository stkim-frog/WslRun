"use client";

import { useEffect, useState } from "react";
import { trackShare } from "../../actions";
import { imgKeyStorageKey } from "@/lib/e2ee";

declare global {
  interface Window {
    Kakao?: {
      init(key: string): void;
      isInitialized(): boolean;
      Share: {
        sendDefault(payload: Record<string, unknown>): void;
        sendScrap(payload: { requestUrl: string }): void;
      };
    };
  }
}

const KAKAO_SDK_URL = "https://t1.kakaocdn.net/kakao_js_sdk/2.8.0/kakao.min.js";

export function ShareButton({
  invitationId,
  title,
  description,
  imageUrl,
  shareUrl,
}: {
  invitationId: string;
  title: string;
  description: string;
  imageUrl: string | null;
  shareUrl: string;
}) {
  const [ready, setReady] = useState(false);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const key = process.env.NEXT_PUBLIC_KAKAO_JS_KEY;
    if (!key || typeof window === "undefined") return;

    const init = () => {
      if (!window.Kakao) return;
      if (!window.Kakao.isInitialized()) {
        window.Kakao.init(key);
      }
      setReady(true);
    };

    if (window.Kakao) {
      init();
      return;
    }
    const script = document.createElement("script");
    script.src = KAKAO_SDK_URL;
    script.onload = init;
    document.head.appendChild(script);
  }, []);

  // E2EE 사진 키가 이 브라우저에 있으면 링크 fragment(#k=)로 함께 전달 —
  // fragment는 서버에 전송되지 않아 DB/로그에 키가 남지 않음
  function shareLink(): string {
    const base = shareUrl || `${window.location.origin}/i/${invitationId}`;
    const key = window.localStorage.getItem(imgKeyStorageKey(invitationId));
    return key ? `${base}#k=${key}` : base;
  }

  function shareViaKakao() {
    const link = shareLink();
    // 피드 템플릿 직접 전송 — OG 스크랩 없이 사진/제목/설명/링크를 즉시 전송 (앱 shareDefault와 동일)
    void trackShare(invitationId);
    window.Kakao?.Share.sendDefault({
      objectType: "feed",
      content: {
        title,
        description: description || undefined,
        imageUrl: imageUrl || undefined,
        link: {
          mobileWebUrl: link,
          webUrl: link,
        },
      },
      buttons: [
        {
          title: "초대장 보기",
          link: {
            mobileWebUrl: link,
            webUrl: link,
          },
        },
      ],
    });
  }

  async function copyLink() {
    const link = shareLink();
    void trackShare(invitationId);
    try {
      await navigator.clipboard.writeText(link);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      window.prompt("링크를 복사하세요", link);
    }
  }

  return (
    <div className="flex gap-2">
      {ready ? (
        <button
          onClick={shareViaKakao}
          className="flex-1 rounded-md bg-[#FEE500] py-3 font-bold text-[#3C1E1E] active:bg-[#f0d900]"
        >
          카카오톡으로 공유하기
        </button>
      ) : (
        <button
          onClick={copyLink}
          className="flex-1 rounded-md bg-neutral-800 py-3 font-bold text-white dark:bg-neutral-200 dark:text-neutral-900"
        >
          {copied ? "링크 복사됨!" : "초대장 링크 복사"}
        </button>
      )}
      {ready && (
        <button
          onClick={copyLink}
          className="rounded-md border border-neutral-300 px-4 py-3 text-sm font-medium dark:border-neutral-600"
          aria-label="링크 복사"
        >
          {copied ? "복사됨" : "링크"}
        </button>
      )}
    </div>
  );
}
