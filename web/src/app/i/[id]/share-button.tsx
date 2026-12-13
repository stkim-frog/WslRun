"use client";

import { useEffect, useState } from "react";
import { getNoticesState, trackShare } from "../../actions";
import {
  decryptBytes,
  imgKeyStorageKey,
  resolveImageKey,
} from "@/lib/e2ee";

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

// 카카오 피드 템플릿은 imageUrl이 사실상 필수 — 사진/일러스트가 없는 초대장은
// OG 기본 이미지(og-default.png)로 폴백해 공유가 항상 동작하도록 한다
const FALLBACK_SHARE_IMAGE = "https://img.thinkthenrun.com/og-default.png";

export function ShareButton({
  invitationId,
  title,
  description,
  imageUrl,
  encImageUrl,
  shareUrl,
}: {
  invitationId: string;
  title: string;
  description: string;
  imageUrl: string | null;
  // 비공개(E2EE) 이미지 암호문 서명 URL — 있으면 공유 시 이미지 2택 제공
  encImageUrl?: string | null;
  shareUrl: string;
}) {
  const [ready, setReady] = useState(false);
  const [copied, setCopied] = useState(false);
  const [pickerOpen, setPickerOpen] = useState(false);
  const [noImageConfirm, setNoImageConfirm] = useState(false);
  const [picking, setPicking] = useState(false);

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

  // 공지사항이 있으면 공유 문구에 함께 포함 — 최대 3건, 본문은 80자로 절단
  async function noticeLines(): Promise<string[]> {
    try {
      const res = await getNoticesState(invitationId);
      if (!res.ok) return [];
      return res.notices.slice(0, 3).map((n) => {
        const title = n.title?.trim();
        const body = (n.body ?? "").replace(/\s+/g, " ").trim();
        const clipped = body.length > 80 ? `${body.slice(0, 80)}…` : body;
        return `📢 ${title ? `${title}: ` : ""}${clipped}`;
      });
    } catch {
      return [];
    }
  }

  async function sendKakao(img: string | null | undefined) {
    const link = shareLink();
    const notices = await noticeLines();
    const desc = [description, ...notices].filter(Boolean).join("\n");
    // 피드 템플릿 직접 전송 — OG 스크랩 없이 사진/제목/설명/링크를 즉시 전송 (앱 shareDefault와 동일)
    void trackShare(invitationId);
    window.Kakao?.Share.sendDefault({
      objectType: "feed",
      content: {
        title,
        description: desc || undefined,
        imageUrl: img || FALLBACK_SHARE_IMAGE,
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

  // 비공개 사진 워터마크 원본 — 복호화 후 공개 버킷에 임시 업로드해 카카오 imageUrl로 사용
  async function watermarkedShareUrl(): Promise<string | null> {
    if (!encImageUrl) return null;
    const keyB64 = resolveImageKey(invitationId);
    if (!keyB64) return null;
    try {
      const res = await fetch(encImageUrl);
      if (!res.ok) return null;
      const enc = new Uint8Array(await res.arrayBuffer());
      const plain = await decryptBytes(enc, keyB64);
      const upRes = await fetch("/api/image-upload", {
        method: "POST",
        headers: { "Content-Type": "image/jpeg", "x-upload-kind": "share" },
        body: plain,
      });
      const data = (await upRes.json()) as { ok?: boolean; url?: string };
      return data.ok && data.url ? data.url : null;
    } catch {
      return null;
    }
  }

  async function pickShareImage(choice: "preview" | "watermark") {
    setPicking(true);
    try {
      if (choice === "preview") {
        void sendKakao(imageUrl);
      } else {
        const url = await watermarkedShareUrl();
        void sendKakao(url);
      }
    } finally {
      setPicking(false);
      setPickerOpen(false);
    }
  }

  function shareViaKakao() {
    // 사진/일러스트 미첨부 시 확인 팝업 — 없으면 OG 기본 이미지로 공유됨
    if (!imageUrl && !encImageUrl) {
      setNoImageConfirm(true);
      return;
    }
    // 비공개 이미지가 있으면 카톡에 보낼 사진을 먼저 선택 (① 픽셀화+워터마크 / ② 워터마크)
    if (encImageUrl) {
      setPickerOpen(true);
      return;
    }
    void sendKakao(imageUrl);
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

      {/* 사진/일러스트 미첨부 공유 확인 */}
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
              사진/일러스트가 없습니다
            </p>
            <p className="mb-3 text-xs leading-relaxed text-neutral-500">
              이 초대장에는 사진 또는 일러스트가 첨부되어 있지 않습니다.
              <br />
              사진·일러스트 없이 카카오톡으로 전송하시겠습니까?
            </p>
            <div className="flex flex-col gap-2">
              <button
                type="button"
                onClick={() => {
                  setNoImageConfirm(false);
                  void sendKakao(imageUrl);
                }}
                className="rounded-md bg-[#FEE500] py-2 text-sm font-bold text-[#3C1E1E]"
              >
                전송하기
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

      {/* 비공개 사진 공유 이미지 선택 — ① 픽셀화+워터마크 / ② 워터마크 */}
      {pickerOpen && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
          onClick={() => !picking && setPickerOpen(false)}
        >
          <div
            className="w-full max-w-xs rounded-xl bg-white p-4 shadow-xl dark:bg-neutral-900"
            onClick={(e) => e.stopPropagation()}
          >
            <p className="mb-1 text-sm font-bold text-neutral-900 dark:text-neutral-100">
              비공개 사진 공유 이미지
            </p>
            <p className="mb-3 text-xs leading-relaxed text-neutral-500">
              ① 픽셀화+워터마크 미리보기 — 안전하지만 흐릿합니다
              <br />
              ② 워터마크 이미지 — 선명하지만 사진 원본에 가깝습니다
            </p>
            <div className="flex flex-col gap-2">
              <button
                type="button"
                disabled={picking}
                onClick={() => void pickShareImage("preview")}
                className="rounded-md border border-neutral-300 py-2 text-sm font-bold text-neutral-700 disabled:opacity-50 dark:border-neutral-600 dark:text-neutral-200"
              >
                {picking ? "처리 중..." : "① 픽셀화+워터마크"}
              </button>
              <button
                type="button"
                disabled={picking}
                onClick={() => void pickShareImage("watermark")}
                className="rounded-md bg-[#FEE500] py-2 text-sm font-bold text-[#3C1E1E] disabled:opacity-50"
              >
                {picking ? "복호화+업로드 중..." : "② 워터마크 이미지"}
              </button>
              <button
                type="button"
                disabled={picking}
                onClick={() => setPickerOpen(false)}
                className="py-1 text-xs text-neutral-400"
              >
                취소
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
