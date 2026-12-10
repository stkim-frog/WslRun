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
import { PixabayPicker } from "../../pixabay-picker";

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
  shareImageUrl,
}: {
  invitationRef: string;
  invitationTitle: string;
  isAdmin: boolean;
  adminToken: string | null;
  shareUrl: string;
  // 공지 사진 없을 때 공유 이미지 폴백 — 초대장 대표 이미지
  shareImageUrl?: string | null;
}) {
  const [notices, setNotices] = useState<Notice[]>([]);
  const [attendeeCount, setAttendeeCount] = useState<number | null>(null);
  const [loaded, setLoaded] = useState(false);
  const [readerKey, setReaderKey] = useState<string | null>(null);
  const [composing, setComposing] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [formTitle, setFormTitle] = useState("");
  const [formBody, setFormBody] = useState("");
  // 공지 사진 — formImageUrl: null=없음, string=R2 URL. formImageFile=새로 고른 파일
  const [formImageUrl, setFormImageUrl] = useState<string | null>(null);
  const [formImageFile, setFormImageFile] = useState<File | null>(null);
  const [formImagePreview, setFormImagePreview] = useState<string | null>(null);
  const [uploading, setUploading] = useState(false);
  const [pixabayOpen, setPixabayOpen] = useState(false);
  // AI 추천 — 공지 내용 키워드로 Pixabay 후보 자동 추천
  const [suggestions, setSuggestions] = useState<
    { id: number; thumb: string; full: string }[]
  >([]);
  const [suggestLoading, setSuggestLoading] = useState(false);
  // AI 작성 — 한 줄 입력 → 제목/본문 자동 채움
  const [oneLiner, setOneLiner] = useState("");
  const [aiWriting, setAiWriting] = useState(false);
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

  function resetForm() {
    setFormTitle("");
    setFormBody("");
    setFormImageUrl(null);
    setFormImageFile(null);
    setFormImagePreview(null);
  }

  function openCreate() {
    setEditingId(null);
    resetForm();
    setComposing(true);
    setError(null);
  }

  function openEdit(n: Notice) {
    setEditingId(n.id);
    setFormTitle(n.title ?? "");
    setFormBody(n.body);
    setFormImageUrl(n.imageUrl);
    setFormImageFile(null);
    setFormImagePreview(n.imageUrl);
    setComposing(true);
    setError(null);
  }

  function pickImage(e: React.ChangeEvent<HTMLInputElement>) {
    const f = e.target.files?.[0];
    e.target.value = "";
    if (!f) return;
    setFormImageFile(f);
    setFormImagePreview((prev) => {
      if (prev?.startsWith("blob:")) URL.revokeObjectURL(prev);
      return URL.createObjectURL(f);
    });
  }

  function removeImage() {
    setFormImageFile(null);
    setFormImageUrl(null);
    setFormImagePreview((prev) => {
      if (prev?.startsWith("blob:")) URL.revokeObjectURL(prev);
      return null;
    });
  }

  // Pixabay/AI 추천 사진 선택 — URL → Blob → File (제출 시 R2 업로드 경로와 동일)
  async function pickRemoteImage(fullUrl: string, name: string) {
    try {
      const res = await fetch(fullUrl);
      if (!res.ok) throw new Error("fetch failed");
      const blob = await res.blob();
      const file = new File([blob], name, {
        type: blob.type || "image/jpeg",
      });
      setFormImageFile(file);
      setFormImageUrl(null);
      setFormImagePreview((prev) => {
        if (prev?.startsWith("blob:")) URL.revokeObjectURL(prev);
        return URL.createObjectURL(blob);
      });
    } catch {
      setError("사진을 가져오지 못했습니다. 다시 시도해주세요.");
    }
  }

  // AI 작성 — 한 줄 입력을 공지 제목/본문으로 변환해 폼에 채움
  async function runAiWrite() {
    const text = oneLiner.trim();
    if (!text || aiWriting) return;
    setAiWriting(true);
    setError(null);
    try {
      const res = await fetch("/api/ai-compose", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text, kind: "notice" }),
      });
      const d = (await res.json()) as {
        ok?: boolean;
        data?: { title?: string | null; body?: string };
      };
      if (!res.ok || !d?.ok || !d.data?.body) {
        setError("AI 작성에 실패했습니다. 다시 시도해주세요.");
        return;
      }
      setFormTitle(d.data.title ?? "");
      setFormBody(d.data.body);
      // 작성된 내용으로 사진 추천도 갱신
      void loadSuggestionsFor(
        `${invitationTitle} 공지: ${d.data.title ?? ""} ${d.data.body}`,
      );
    } catch {
      setError("네트워크 오류로 AI 작성에 실패했습니다.");
    } finally {
      setAiWriting(false);
    }
  }

  // AI 추천 — 공지 제목/내용 키워드로 Pixabay 사진 후보 조회
  async function loadSuggestions() {
    const context =
      `${invitationTitle} 공지: ${formTitle} ${formBody}`.trim() ||
      invitationTitle;
    await loadSuggestionsFor(context);
  }

  async function loadSuggestionsFor(context: string) {
    if (suggestLoading) return;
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
      if (d?.ok && Array.isArray(d.photos)) {
        setSuggestions(d.photos);
      }
    } catch {
      // 추천 실패는 조용히 — 수동 검색/업로드로 진행 가능
    } finally {
      setSuggestLoading(false);
    }
  }

  // 공지 사진 업로드 — kind=public (R2 pub-*.jpg)
  async function uploadImage(file: File): Promise<string | null> {
    try {
      const res = await fetch("/api/image-upload", {
        method: "POST",
        headers: {
          "Content-Type": file.type || "image/jpeg",
          "x-upload-kind": "public",
        },
        body: file,
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      return data.ok && data.url ? data.url : null;
    } catch {
      return null;
    }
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
    // 새 사진 선택 시 먼저 업로드 — 실패하면 등록 중단
    let imageUrl = formImageUrl;
    if (formImageFile) {
      setUploading(true);
      const uploaded = await uploadImage(formImageFile);
      setUploading(false);
      if (!uploaded) {
        setBusy(false);
        setError("사진 업로드에 실패했습니다. 다시 시도해주세요.");
        return;
      }
      imageUrl = uploaded;
    }
    const res = editingId
      ? await updateNoticeAction(
          invitationRef,
          adminToken,
          editingId,
          formTitle,
          body,
          imageUrl,
        )
      : await createNoticeAction(
          invitationRef,
          adminToken,
          formTitle,
          body,
          imageUrl,
        );
    setBusy(false);
    if (res.ok) {
      setComposing(false);
      setEditingId(null);
      resetForm();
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
    // 공유 이미지 — 공지 사진 → 초대장 대표 이미지 → OG 기본 이미지 순
    const img = n.imageUrl ?? shareImageUrl ?? FALLBACK_SHARE_IMAGE;
    window.Kakao?.Share.sendDefault({
      objectType: "feed",
      content: {
        title: `📢 ${invitationTitle} — 새 공지`,
        description: summary,
        imageUrl: img,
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
          {/* AI 작성 — 한 줄 입력 → 제목/본문 자동 채움 */}
          <div className="mb-2 flex gap-1.5">
            <input
              value={oneLiner}
              onChange={(e) => setOneLiner(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === "Enter") {
                  e.preventDefault();
                  void runAiWrite();
                }
              }}
              placeholder="✨ AI로 공지 작성 — 변경 사항을 적으면 제목·본문을 채워드립니다 (예: 장소가 B식당으로 변경)"
              className="min-w-0 flex-1 rounded-md border border-neutral-300 px-2.5 py-1.5 text-sm dark:border-neutral-600 dark:bg-neutral-800"
            />
            <button
              type="button"
              onClick={() => void runAiWrite()}
              disabled={aiWriting || !oneLiner.trim()}
              className="shrink-0 rounded-md border border-yellow-400 bg-yellow-50 px-2.5 py-1.5 text-xs font-bold text-yellow-800 disabled:opacity-50 dark:bg-yellow-950 dark:text-yellow-200"
            >
              {aiWriting ? "작성 중…" : "AI 작성"}
            </button>
          </div>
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
          {/* 공지 사진 첨부 — 선택/미리보기/삭제 */}
          <div className="mb-2">
            <input
              type="file"
              accept="image/*"
              onChange={pickImage}
              className="hidden"
              id="notice-image-input"
            />
            <p className="mb-1.5 text-[11px] font-bold text-neutral-500 dark:text-neutral-400">
              🖼️ 실사사진첨부
            </p>
            {formImagePreview ? (
              <div className="relative inline-block">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img
                  src={formImagePreview}
                  alt="공지 사진"
                  className="h-20 w-20 rounded-md border border-neutral-300 object-cover dark:border-neutral-600"
                />
                <button
                  type="button"
                  onClick={removeImage}
                  className="absolute -right-1.5 -top-1.5 flex h-5 w-5 items-center justify-center rounded-full bg-neutral-800 text-[10px] text-white"
                  aria-label="사진 삭제"
                >
                  ✕
                </button>
              </div>
            ) : (
              <div className="grid grid-cols-3 gap-1.5">
                <label
                  htmlFor="notice-image-input"
                  className="flex cursor-pointer items-center justify-center gap-1 rounded-md border border-dashed border-neutral-300 px-1 py-2 text-[11px] font-medium text-neutral-500 dark:border-neutral-600"
                >
                  📷 앨범
                </label>
                <button
                  type="button"
                  onClick={() => setPixabayOpen(true)}
                  className="flex items-center justify-center gap-1 rounded-md border border-neutral-300 px-1 py-2 text-[11px] font-medium text-neutral-600 dark:border-neutral-600 dark:text-neutral-300"
                >
                  🔍 Pixabay
                </button>
                <button
                  type="button"
                  onClick={() => void loadSuggestions()}
                  disabled={suggestLoading}
                  className="flex items-center justify-center gap-1 rounded-md border border-neutral-300 px-1 py-2 text-[11px] font-medium text-neutral-600 disabled:opacity-50 dark:border-neutral-600 dark:text-neutral-300"
                >
                  {suggestLoading ? "추천 중…" : "✨ AI추천"}
                </button>
              </div>
            )}
            {formImageFile && (
              <span className="ml-2 text-[11px] text-neutral-400">
                {formImageFile.name}
              </span>
            )}
            {/* AI 추천 사진 후보 — 탭하면 선택 */}
            {(suggestLoading || suggestions.length > 0) && (
              <div className="mt-2">
                <p className="mb-1 text-[11px] text-neutral-400">
                  ✨ 공지 내용에 맞는 사진 추천 — 탭하여 선택
                </p>
                <div className="flex gap-1.5 overflow-x-auto pb-1">
                  {suggestLoading && suggestions.length === 0 && (
                    <span className="py-3 text-[11px] text-neutral-400">
                      사진을 고르는 중…
                    </span>
                  )}
                  {suggestions.map((p) => (
                    <button
                      key={p.id}
                      type="button"
                      onClick={() =>
                        void pickRemoteImage(p.full, `pixabay-${p.id}.jpg`)
                      }
                      className="relative h-16 w-16 shrink-0 overflow-hidden rounded-md border border-neutral-200 transition hover:border-yellow-400"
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
              </div>
            )}
          </div>
          {error && <p className="mb-2 text-xs text-red-500">{error}</p>}
          <div className="flex gap-2">
            <button
              onClick={() => void submit()}
              disabled={busy || uploading}
              className="flex-1 rounded-md bg-yellow-400 py-2 text-sm font-bold text-yellow-950 disabled:opacity-50"
            >
              {busy || uploading
                ? uploading
                  ? "사진 업로드 중..."
                  : "저장 중..."
                : editingId
                  ? "수정 저장"
                  : "공지 등록"}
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
            {n.imageUrl && (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={n.imageUrl}
                alt="공지 사진"
                className="mt-2 max-h-48 w-full rounded-md object-cover"
                loading="lazy"
              />
            )}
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
      <PixabayPicker
        open={pixabayOpen}
        onSelect={(url, name) => void pickRemoteImage(url, name)}
        onClose={() => setPixabayOpen(false)}
      />
    </section>
  );
}
