"use client";

import { useRouter } from "next/navigation";
import { useEffect, useState, useTransition } from "react";
import {
  deleteAllInvitations,
  deleteInvitation,
  getRecommendedInvitations,
  updateInvitation,
  verifyAdminToken,
  type RecommendedItem,
} from "../actions";
import { ImageField } from "../image-field";

export interface ListItem {
  ref: string;
  id: string;
  title: string;
  description: string | null;
  eventAt: string;
  placeName: string | null;
  placeAddress: string | null;
  placeUrl: string | null;
  imageUrl: string | null;
  capacity: number;
  shareCount: number;
  attendCount: number;
}

const TOKEN_PREFIX = "wslrun_admin:";
const MASTER_KEY = "wslrun_admin_master";
const RESPONDED_NAMES_KEY = "wslrun_responded_names";
const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-base dark:border-neutral-700 dark:bg-neutral-900";
const label = "block text-sm font-medium mb-1";

function tokenKey(ref: string) {
  return TOKEN_PREFIX + ref;
}

export function ListClient({ items }: { items: ListItem[] }) {
  const [masterToken, setMasterToken] = useState<string | null>(null);
  const [masterInput, setMasterInput] = useState("");
  const [masterPending, startMasterTransition] = useTransition();
  const [deleteAllPending, startDeleteAllTransition] = useTransition();
  const [masterMessage, setMasterMessage] = useState<string | null>(null);
  const [recommended, setRecommended] = useState<RecommendedItem[]>([]);

  // 저장된 마스터 키 복원 (SSR 하이드레이션 불일치를 피해 effect에서 읽음)
  useEffect(() => {
    const saved = window.localStorage.getItem(MASTER_KEY);
    if (!saved) return;
    const id = setTimeout(() => setMasterToken(saved), 0);
    return () => clearTimeout(id);
  }, []);

  // 추천 모임 — 이 브라우저에서 응답에 사용한 이름과 함께 참석한 멤버 기준 (앱과 동일)
  useEffect(() => {
    let cancelled = false;
    try {
      const raw = window.localStorage.getItem(RESPONDED_NAMES_KEY);
      const names: string[] = raw ? (JSON.parse(raw) as string[]) : [];
      if (names.length === 0) return;
      getRecommendedInvitations(names)
        .then((items) => {
          if (!cancelled) setRecommended(items);
        })
        .catch(() => {});
    } catch {
      // 파싱 실패 시 추천만 생략
    }
    return () => {
      cancelled = true;
    };
  }, []);

  function unlock() {
    const t = masterInput.trim();
    if (!t) return;
    startMasterTransition(async () => {
      const result = await verifyAdminToken(t);
      if (result.ok) {
        window.localStorage.setItem(MASTER_KEY, t);
        setMasterToken(t);
        setMasterInput("");
        setMasterMessage(null);
      } else {
        setMasterMessage("관리자 키가 올바르지 않습니다.");
      }
    });
  }

  function lock() {
    window.localStorage.removeItem(MASTER_KEY);
    setMasterToken(null);
  }

  function deleteAll() {
    if (
      !window.confirm(
        `모든 초대장(${items.length}개)과 모든 응답을 삭제합니다. 되돌릴 수 없습니다. 계속할까요?`,
      )
    ) {
      return;
    }
    if (masterToken == null) return;
    startDeleteAllTransition(async () => {
      const result = await deleteAllInvitations(masterToken);
      if (result.ok) {
        setMasterMessage("모든 초대장이 삭제되었습니다.");
      } else {
        setMasterMessage("전체 삭제에 실패했습니다.");
      }
    });
  }

  return (
    <div>
      {/* 마스터 관리자 모드 — 한 번 입력하면 모든 초대장 수정/삭제 가능 */}
      {masterToken ? (
        <div>
        <div className="mb-1 flex items-center justify-between rounded-lg border border-yellow-300 bg-yellow-50 px-3 py-2 dark:border-yellow-800 dark:bg-yellow-950/40">
          <span className="text-xs font-bold text-yellow-700 dark:text-yellow-400">
            관리자 모드
          </span>
          <span className="flex items-center gap-3">
            <button
              onClick={deleteAll}
              disabled={deleteAllPending}
              className="text-xs font-bold text-red-600 disabled:opacity-40 dark:text-red-400"
            >
              {deleteAllPending ? "삭제 중..." : "전체 삭제"}
            </button>
            <button
              onClick={lock}
              className="text-xs text-neutral-400 underline"
            >
              해제
            </button>
          </span>
        </div>
        {masterMessage && (
          <p className="mb-3 text-xs text-neutral-500">{masterMessage}</p>
        )}
        </div>
      ) : (
        <div className="mb-3 rounded-lg border border-neutral-200 p-2.5 dark:border-neutral-700">
          <div className="flex gap-2">
            <input
              type="password"
              value={masterInput}
              onChange={(e) => setMasterInput(e.target.value)}
              onKeyDown={(e) => e.key === "Enter" && unlock()}
              placeholder="관리자 키 또는 마스터 암호 (수정/삭제/전체 삭제용)"
              className={`${input} flex-1 py-1.5 text-sm`}
            />
            <button
              onClick={unlock}
              disabled={masterPending}
              className="shrink-0 rounded-md bg-yellow-400 px-3 text-xs font-bold text-neutral-900 disabled:opacity-40"
            >
              {masterPending ? "..." : "인증"}
            </button>
          </div>
          {masterMessage && (
            <p className="mt-1 text-xs text-red-500">{masterMessage}</p>
          )}
        </div>
      )}

      {items.length === 0 ? (
        <p className="rounded-lg border border-dashed border-neutral-300 p-6 text-center text-sm text-neutral-500 dark:border-neutral-700">
          아직 만들어진 초대장이 없습니다.
        </p>
      ) : (
        <ul className="space-y-3">
          {items.map((item) => (
            <InvitationCard key={item.id} item={item} masterToken={masterToken} />
          ))}
        </ul>
      )}

      {/* 추천 모임 — 내가 응답한 이름과 함께한 멤버가 있는 초대장 (최대 5건) */}
      {recommended.length > 0 && (
        <section className="mt-6">
          <div className="mb-2 flex items-baseline gap-2 px-1">
            <span className="text-lg">🍞</span>
            <h2 className="text-[17px] font-bold text-neutral-900 dark:text-neutral-100">
              추천 모임
            </h2>
            <span className="text-[11px] text-neutral-400">
              내가 응답한 이름과 함께한 멤버 기준
            </span>
          </div>
          <ul className="space-y-3">
            {recommended.map((r) => (
              <li key={r.id}>
                <a
                  href={`/i/${encodeURIComponent(r.ref)}`}
                  className="flex items-center gap-3 rounded-lg border border-neutral-200 bg-white p-2.5 dark:border-neutral-700 dark:bg-neutral-900"
                >
                  <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-[10px] bg-yellow-400/30 text-xl">
                    🍞
                  </div>
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-sm font-bold text-neutral-900 dark:text-neutral-100">
                      {r.title}
                    </p>
                    <p className="truncate text-xs text-neutral-500">
                      {formatEventAt(r.eventAt)}
                      {r.placeName ? ` · ${r.placeName}` : ""}
                    </p>
                    <p className="mt-0.5 text-[11px] font-semibold text-blue-700 dark:text-blue-400">
                      추천 {r.recCount}회
                    </p>
                  </div>
                  <span className="shrink-0 text-xs text-neutral-400">›</span>
                </a>
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  );
}

// '2026. 12. 6 (일) 19:00' — 앱 formatEventAt과 동일 포맷
function formatEventAt(iso: string): string {
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return "";
  const weekdays = ["일", "월", "화", "수", "목", "금", "토"];
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${dt.getFullYear()}. ${dt.getMonth() + 1}. ${dt.getDate()} (${weekdays[dt.getDay()]}) ${pad(dt.getHours())}:${pad(dt.getMinutes())}`;
}

function InvitationCard({
  item,
  masterToken,
}: {
  item: ListItem;
  masterToken: string | null;
}) {
  const [expanded, setExpanded] = useState(false);
  const when = new Date(item.eventAt).toLocaleString("ko-KR", {
    month: "long",
    day: "numeric",
    weekday: "short",
    hour: "numeric",
    minute: "2-digit",
  });

  return (
    <li className="rounded-lg border border-neutral-200 dark:border-neutral-700">
      <a
        href={`/i/${encodeURI(item.ref)}`}
        className="flex items-center gap-3 p-2.5 active:bg-neutral-50 dark:active:bg-neutral-800"
      >
        {item.imageUrl ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src={item.imageUrl}
            alt=""
            className="h-14 w-14 shrink-0 rounded-md object-cover"
          />
        ) : (
          <div className="flex h-14 w-14 shrink-0 items-center justify-center rounded-md bg-yellow-100 text-xl dark:bg-yellow-900/40">
            🏃
          </div>
        )}
        <div className="min-w-0 flex-1">
          <p className="truncate text-sm font-bold">{item.title}</p>
          <p className="truncate text-xs text-neutral-500">
            {when}
            {item.placeName ? ` · ${item.placeName}` : ""}
          </p>
          <p className="mt-0.5 text-xs text-neutral-400">
            참석 {item.attendCount}/{item.capacity}
            {item.shareCount > 0 && ` · 공유 ${item.shareCount}`}
          </p>
        </div>
        <span className="shrink-0 text-xs text-neutral-400">›</span>
      </a>
      <div className="border-t border-neutral-100 px-2.5 py-1.5 dark:border-neutral-800">
        <button
          onClick={() => setExpanded((v) => !v)}
          className="text-xs font-medium text-neutral-400"
        >
          {expanded ? "관리 접기" : "관리 (수정/삭제)"}
        </button>
        {expanded && <AdminControls item={item} masterToken={masterToken} />}
      </div>
    </li>
  );
}

function AdminControls({
  item,
  masterToken,
}: {
  item: ListItem;
  masterToken: string | null;
}) {
  const router = useRouter();
  const [token, setToken] = useState("");
  const [editing, setEditing] = useState(false);
  const [pending, startTransition] = useTransition();
  const [message, setMessage] = useState<string | null>(null);

  // 상세 페이지 ?t= 로 진입한 관리자 토큰이 localStorage에 저장돼 있으면 재사용
  useEffect(() => {
    const saved = window.localStorage.getItem(tokenKey(item.ref));
    if (!saved) return;
    const id = setTimeout(() => setToken(saved), 0);
    return () => clearTimeout(id);
  }, [item.ref]);

  function saveToken() {
    const t = token.trim();
    if (!t) return;
    window.localStorage.setItem(tokenKey(item.ref), t);
    setMessage("관리자 토큰이 저장되었습니다.");
  }

  function removeToken() {
    window.localStorage.removeItem(tokenKey(item.ref));
    setToken("");
    setEditing(false);
    setMessage(null);
  }

  // 마스터 키가 있으면 모든 초대장에 공통 적용, 없으면 초대장별 토큰 사용
  const authToken = masterToken ?? token.trim();

  function submitEdit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const fd = new FormData(e.currentTarget);
    startTransition(async () => {
      const result = await updateInvitation(item.ref, authToken, fd);
      if (result.ok) {
        setEditing(false);
        setMessage("수정되었습니다.");
        router.refresh();
      } else if (result.reason === "unauthorized") {
        setMessage("관리자 토큰이 올바르지 않습니다.");
      } else if (result.reason === "invalid") {
        setMessage("필수 항목(제목/일시/정원)을 확인해주세요.");
      } else {
        setMessage(result.message ?? "수정에 실패했습니다.");
      }
    });
  }

  function remove() {
    if (
      !window.confirm(
        `"${item.title}" 초대장과 모든 응답을 삭제합니다. 되돌릴 수 없습니다. 계속할까요?`,
      )
    ) {
      return;
    }
    startTransition(async () => {
      const result = await deleteInvitation(item.ref, authToken);
      if (result.ok) {
        setMessage("삭제되었습니다.");
        router.refresh();
      } else if (result.reason === "unauthorized") {
        setMessage("관리자 토큰이 올바르지 않습니다.");
      } else {
        setMessage(result.message ?? "삭제에 실패했습니다.");
      }
    });
  }

  const dtLocal = toLocalInput(item.eventAt);

  return (
    <div className="mt-2 space-y-2 border-t border-neutral-100 pt-2 dark:border-neutral-800">
      {!masterToken && (
        <>
          <div className="flex gap-2">
            <input
              type="password"
              value={token}
              onChange={(e) => setToken(e.target.value)}
              placeholder="관리자 토큰"
              className={`${input} flex-1 py-1.5 text-sm`}
            />
            <button
              onClick={saveToken}
              className="shrink-0 rounded-md border border-neutral-300 px-3 text-xs font-bold dark:border-neutral-600"
            >
              저장
            </button>
            <button
              onClick={removeToken}
              className="shrink-0 rounded-md border border-neutral-300 px-3 text-xs text-neutral-400 dark:border-neutral-600"
            >
              삭제
            </button>
          </div>
          <p className="text-[11px] text-neutral-400">
            토큰은 초대장 생성 직후 주소의 ?t= 값입니다. 상단 관리자 키를 입력하면
            모든 초대장을 관리할 수 있습니다.
          </p>
        </>
      )}

      <div className="flex gap-2">
        <button
          onClick={() => setEditing((v) => !v)}
          disabled={pending}
          className="flex-1 rounded-md border border-neutral-300 py-2 text-sm font-bold disabled:opacity-40 dark:border-neutral-600"
        >
          {editing ? "수정 닫기" : "수정"}
        </button>
        <button
          onClick={remove}
          disabled={pending}
          className="flex-1 rounded-md border border-red-300 py-2 text-sm font-bold text-red-600 disabled:opacity-40 dark:border-red-800 dark:text-red-400"
        >
          {pending ? "처리 중..." : "삭제"}
        </button>
      </div>

      {editing && (
        <form onSubmit={submitEdit} className="space-y-2">
          <div>
            <label className={label}>모임 이름 *</label>
            <input name="title" required defaultValue={item.title} className={input} />
          </div>
          <div>
            <label className={label}>일시 *</label>
            <input
              name="event_at"
              type="datetime-local"
              required
              defaultValue={dtLocal}
              className={input}
            />
          </div>
          <div>
            <label className={label}>정원 *</label>
            <input
              name="capacity"
              type="number"
              min={1}
              required
              defaultValue={item.capacity}
              className={input}
            />
          </div>
          <div>
            <label className={label}>장소</label>
            <input
              name="place_name"
              defaultValue={item.placeName ?? ""}
              className={input}
            />
          </div>
          <div>
            <label className={label}>주소</label>
            <input
              name="place_address"
              defaultValue={item.placeAddress ?? ""}
              className={input}
            />
          </div>
          <div>
            <label className={label}>홈페이지 링크</label>
            <input
              name="place_url"
              type="url"
              defaultValue={item.placeUrl ?? ""}
              className={input}
              placeholder="https://example.com"
            />
          </div>
          <div>
            <label className={label}>장소 사진 (변경 시에만 선택)</label>
            <ImageField
              keyStorageRef={item.ref}
              className="w-full text-sm"
            />
          </div>
          <div>
            <label className={label}>안내 메시지</label>
            <textarea
              name="description"
              rows={2}
              defaultValue={item.description ?? ""}
              className={input}
            />
          </div>
          <button
            type="submit"
            disabled={pending}
            className="w-full rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900 disabled:opacity-40"
          >
            {pending ? "저장 중..." : "저장"}
          </button>
        </form>
      )}

      {message && <p className="text-xs text-neutral-500">{message}</p>}
    </div>
  );
}

// ISO → datetime-local 입력용 로컬 시간 문자열
function toLocalInput(iso: string): string {
  const d = new Date(iso);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
