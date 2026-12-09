"use client";

import { useCallback, useEffect, useState } from "react";
import {
  createNoticeAction,
  deleteNoticeAction,
  getNoticesState,
  toggleNoticeReadAction,
  updateNoticeAction,
  type NoticeState,
} from "../../actions";
import { getOrCreateRespondentKey } from "@/lib/resp-crypto";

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
const FALLBACK_SHARE_IMAGE = "https://img.thinkthenrun.com/og-default.png";

type Notice = NoticeState["notices"][number];

// 공지사항 섹션 — 수신자: 목록+확인 버튼 / 주최자: 작성·수정·삭제+확인 현황+공유
export function NoticeSection({
  invitationRef,
  invitationTitle,
  isAdmin,
  adminToken,
  shareUrl,
}: {
  invitationRef: string;
  invitationTitle: string;
  isAdmin: boolean;
  adminToken: string | null;
  shareUrl: string;
}) {
  const [notices, setNotices] = useState<Notice[]>([]);
  const [attendeeCount, setAttendeeCount] = useState<number | null>(null);
  const [loaded, setLoaded] = useState(false);
  const [readerKey, setReaderKey] = useState<string | null>(null);
  const [composing, setComposing] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [formTitle, setFormTitle] = useState("");
  const [formBody, setFormBody] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [kakaoReady, setKakaoReady] = useState(false);

  const load = useCallback(async () => {
    const key = getOrCreateRespondentKey(invitationRef);
    const res = await getNoticesState(
      invitationRef,
      key,
      isAdmin ? adminToken ?? undefined : undefined,
    );
    // setState는 모두 await 이후 — effect 내 동기 setState 금지 (react-hooks lint)
    setReaderKey(key);
    if (res.ok) {
      setNotices(res.notices);
      setAttendeeCount(res.stats?.attendeeCount ?? null);
    }
    setLoaded(true);
  }, [invitationRef, isAdmin, adminToken]);

  useEffect(() => {
    // 마운트 시 1회 로드 — setTimeout으로 비동기 경계 생성 (react-hooks lint 대응)
    const id = setTimeout(() => void load(), 0);
    return () => clearTimeout(id);
  }, [load]);

  // 카카오 SDK 로드 (공지 공유용)
  useEffect(() => {
    const key = process.env.NEXT_PUBLIC_KAKAO_JS_KEY;
    if (!key || typeof window === "undefined") return;
    const init = () => {
      if (!window.Kakao) return;
      if (!window.Kakao.isInitialized()) window.Kakao.init(key);
      setKakaoReady(true);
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

  async function toggleRead(n: Notice) {
    if (!readerKey) return;
    const next = !n.readByMe;
    // 낙관적 업데이트
    setNotices((prev) =>
      prev.map((x) =>
        x.id === n.id
          ? {
              ...x,
              readByMe: next,
              readCount: Math.max(0, x.readCount + (next ? 1 : -1)),
            }
          : x,
      ),
    );
    await toggleNoticeReadAction(
      invitationRef,
      n.id,
      readerKey,
      next,
    );
    // 응답자 여부에 따른 집계는 서버만 알 수 있으므로 항상 재조회
    void load();
  }

  function openCreate() {
    setEditingId(null);
    setFormTitle("");
    setFormBody("");
    setComposing(true);
    setError(null);
  }

  function openEdit(n: Notice) {
    setEditingId(n.id);
    setFormTitle(n.title ?? "");
    setFormBody(n.body);
    setComposing(true);
    setError(null);
  }

  async function submit() {
    if (!adminToken || busy) return;
    const body = formBody.trim();
    if (!body) {
      setError("내용을 입력해주세요.");
      return;
    }
    setBusy(true);
    setError(null);
    const res = editingId
      ? await updateNoticeAction(
          invitationRef,
          adminToken,
          editingId,
          formTitle,
          body,
        )
      : await createNoticeAction(invitationRef, adminToken, formTitle, body);
    setBusy(false);
    if (res.ok) {
      setComposing(false);
      setEditingId(null);
      setFormTitle("");
      setFormBody("");
      await load();
    } else {
      setError("저장에 실패했습니다. 다시 시도해주세요.");
    }
  }

  async function remove(n: Notice) {
    if (!adminToken || busy) return;
    if (!window.confirm("이 공지를 삭제할까요?")) return;
    setBusy(true);
    const res = await deleteNoticeAction(invitationRef, adminToken, n.id);
    setBusy(false);
    if (res.ok) await load();
  }

  function shareNotice(n: Notice) {
    if (!window.Kakao?.isInitialized?.() && !kakaoReady) return;
    const summary = (n.title || n.body).slice(0, 80);
    window.Kakao?.Share.sendDefault({
      objectType: "feed",
      content: {
        title: `📢 ${invitationTitle} — 새 공지`,
        description: summary,
        imageUrl: FALLBACK_SHARE_IMAGE,
        link: { mobileWebUrl: shareUrl, webUrl: shareUrl },
      },
      buttons: [
        {
          title: "공지 확인하기",
          link: { mobileWebUrl: shareUrl, webUrl: shareUrl },
        },
      ],
    });
  }

  const fmtDate = (iso: string) => {
    const d = new Date(iso);
    return `${d.getMonth() + 1}/${d.getDate()} ${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
  };

  // 공지 없음 + 비관리자 → 섹션 자체를 렌더하지 않음
  if (loaded && notices.length === 0 && !isAdmin) return null;

  return (
    <section className="mt-4 rounded-lg border border-yellow-200 bg-yellow-50 p-3 dark:border-yellow-900/50 dark:bg-yellow-950/20">
      <div className="mb-2 flex items-center justify-between">
        <span className="text-sm font-bold text-yellow-800 dark:text-yellow-300">
          📢 공지{notices.length > 0 ? ` ${notices.length}건` : ""}
        </span>
        {isAdmin && !composing && (
          <button
            onClick={openCreate}
            className="rounded-md bg-yellow-400 px-2.5 py-1 text-xs font-bold text-yellow-950"
          >
            공지 작성
          </button>
        )}
      </div>

      {composing && isAdmin && (
        <div className="mb-3 rounded-md border border-yellow-300 bg-white p-3 dark:border-yellow-800 dark:bg-neutral-900">
          <input
            value={formTitle}
            onChange={(e) => setFormTitle(e.target.value)}
            placeholder="제목 (선택)"
            maxLength={80}
            className="mb-2 w-full rounded-md border border-neutral-300 px-2.5 py-1.5 text-sm dark:border-neutral-600 dark:bg-neutral-800"
          />
          <textarea
            value={formBody}
            onChange={(e) => setFormBody(e.target.value)}
            placeholder="공지 내용 (예: 장소가 A에서 B로 변경되었습니다)"
            rows={3}
            maxLength={1000}
            className="mb-2 w-full rounded-md border border-neutral-300 px-2.5 py-1.5 text-sm dark:border-neutral-600 dark:bg-neutral-800"
          />
          {error && <p className="mb-2 text-xs text-red-500">{error}</p>}
          <div className="flex gap-2">
            <button
              onClick={() => void submit()}
              disabled={busy}
              className="flex-1 rounded-md bg-yellow-400 py-2 text-sm font-bold text-yellow-950 disabled:opacity-50"
            >
              {busy ? "저장 중..." : editingId ? "수정 저장" : "공지 등록"}
            </button>
            <button
              onClick={() => {
                setComposing(false);
                setEditingId(null);
              }}
              className="rounded-md border border-neutral-300 px-3 py-2 text-sm dark:border-neutral-600"
            >
              취소
            </button>
          </div>
        </div>
      )}

      <ul className="space-y-2">
        {notices.map((n) => (
          <li
            key={n.id}
            className="rounded-md border border-yellow-200 bg-white p-3 dark:border-yellow-900/40 dark:bg-neutral-900"
          >
            <div className="mb-1 flex items-baseline justify-between gap-2">
              <span className="text-[11px] text-neutral-400">
                {fmtDate(n.createdAt)}
                {n.updatedAt !== n.createdAt && " (수정됨)"}
              </span>
              <span className="text-[11px] text-neutral-400">
                {n.readCount}명 확인
              </span>
            </div>
            {n.title && (
              <p className="mb-0.5 text-sm font-bold text-neutral-900 dark:text-neutral-100">
                {n.title}
              </p>
            )}
            <p className="whitespace-pre-wrap text-sm leading-relaxed text-neutral-700 dark:text-neutral-300">
              {n.body}
            </p>
            <div className="mt-2 flex items-center gap-2">
              <button
                onClick={() => void toggleRead(n)}
                className={`rounded-md px-3 py-1.5 text-xs font-bold ${
                  n.readByMe
                    ? "bg-neutral-200 text-neutral-500 dark:bg-neutral-700 dark:text-neutral-400"
                    : "bg-yellow-400 text-yellow-950"
                }`}
              >
                {n.readByMe ? "✓ 확인함" : "확인했습니다"}
              </button>
              {isAdmin && (
                <>
                  {kakaoReady && (
                    <button
                      onClick={() => shareNotice(n)}
                      className="rounded-md border border-yellow-400 px-2.5 py-1.5 text-xs font-bold text-yellow-800 dark:text-yellow-300"
                    >
                      카톡 공유
                    </button>
                  )}
                  <button
                    onClick={() => openEdit(n)}
                    className="rounded-md border border-neutral-300 px-2.5 py-1.5 text-xs dark:border-neutral-600"
                  >
                    수정
                  </button>
                  <button
                    onClick={() => void remove(n)}
                    disabled={busy}
                    className="rounded-md border border-red-200 px-2.5 py-1.5 text-xs text-red-500 dark:border-red-900"
                  >
                    삭제
                  </button>
                </>
              )}
            </div>
            {isAdmin && attendeeCount !== null && (
              <p className="mt-1.5 text-[11px] text-neutral-500">
                참석자 확인 {n.respondentReadCount}/{attendeeCount}명
                {n.readCount > n.respondentReadCount &&
                  ` · 링크 확인 ${n.readCount - n.respondentReadCount}명`}
              </p>
            )}
          </li>
        ))}
      </ul>
    </section>
  );
}
