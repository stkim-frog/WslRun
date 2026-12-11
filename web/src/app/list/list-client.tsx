"use client";

import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, useTransition } from "react";
import {
  deleteAllInvitations,
  deleteInvitation,
  getRegistryInvitations,
  setInvitationLocked,
  updateInvitation,
  verifyAdminToken,
  type RegistryListItem,
} from "../actions";
import { ImageField } from "../image-field";
import {
  GreetingSuggest,
  insertGreeting,
  removeGreeting,
} from "../greeting-suggest";
import { downloadKeyBackup } from "@/lib/key-backup";
import {
  getRegistry,
  removeRegistryEntry,
  setRegistryHidden,
  type RegistryEntry,
} from "@/lib/registry";
import { CardListSection } from "./card-list";

const MASTER_KEY = "wslrun_admin_master";
const TOKEN_PREFIX = "wslrun_admin:";
const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-base dark:border-neutral-700 dark:bg-neutral-900";
const label = "block text-sm font-medium mb-1";

function tokenKey(ref: string) {
  return TOKEN_PREFIX + ref;
}

export function ListClient() {
  const [masterToken, setMasterToken] = useState<string | null>(null);
  const [masterInput, setMasterInput] = useState("");
  const [masterPending, startMasterTransition] = useTransition();
  const [deleteAllPending, startDeleteAllTransition] = useTransition();
  const [masterMessage, setMasterMessage] = useState<string | null>(null);
  const [showAdminModal, setShowAdminModal] = useState(false);

  // 폐쇄형 목록 — 기기 로컬 레지스트리 기반
  const [registry, setRegistry] = useState<RegistryEntry[]>([]);
  const [items, setItems] = useState<RegistryListItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [showHidden, setShowHidden] = useState(false);
  // 역할 탭 — 'made'=초대한 초대장, 'received'=초대받은 초대장
  const [listTab, setListTab] = useState<"made" | "received">("made");
  // 상위 탭 — 초대장 / 인사 카드 분리
  const [mainTab, setMainTab] = useState<"invite" | "card">("invite");

  // 저장된 마스터 키 복원 (SSR 하이드레이션 불일치를 피해 effect에서 읽음)
  useEffect(() => {
    const saved = window.localStorage.getItem(MASTER_KEY);
    if (!saved) return;
    const id = setTimeout(() => setMasterToken(saved), 0);
    return () => clearTimeout(id);
  }, []);

  // 레지스트리 → 서버에서 해당 ref들만 조회 → 삭제된 항목은 레지스트리에서 정리
  useEffect(() => {
    let cancelled = false;
    const load = async () => {
      const entries = getRegistry();
      setRegistry(entries);
      if (entries.length === 0) {
        setItems([]);
        setLoading(false);
        return;
      }
      const found = await getRegistryInvitations(entries.map((e) => e.ref));
      if (cancelled) return;
      const foundRefs = new Set(found.map((f) => f.ref));
      const missing = entries.filter((e) => !foundRefs.has(e.ref));
      if (missing.length > 0) {
        const keep = entries.filter((e) => foundRefs.has(e.ref));
        window.localStorage.setItem("wslrun_registry", JSON.stringify(keep));
        setRegistry(keep);
      }
      setItems(found);
      setLoading(false);
    };
    void load();
    return () => {
      cancelled = true;
    };
  }, []);

  // 숨기기는 soft-delete — hidden 플래그만 설정, 숨긴 항목 섹션에서 복원 가능
  function hide(ref: string) {
    setRegistryHidden(ref, true);
    setRegistry((prev) =>
      prev.map((e) => (e.ref === ref ? { ...e, hidden: true } : e)),
    );
  }

  function restore(ref: string) {
    setRegistryHidden(ref, false);
    setRegistry((prev) =>
      prev.map((e) =>
        e.ref === ref ? { ...e, hidden: undefined } : e,
      ),
    );
  }

  // 서버에서 삭제된 항목 등 완전 제거
  function purge(ref: string) {
    removeRegistryEntry(ref);
    setRegistry((prev) => prev.filter((e) => e.ref !== ref));
    setItems((prev) => prev.filter((i) => i.ref !== ref));
  }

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
        setItems([]);
        setRegistry([]);
        window.localStorage.removeItem("wslrun_registry");
      } else {
        setMasterMessage("전체 삭제에 실패했습니다.");
      }
    });
  }

  const [backupMsg, setBackupMsg] = useState<string | null>(null);

  function exportKeys() {
    const total = downloadKeyBackup();
    setBackupMsg(
      total > 0
        ? `백업 파일을 다운로드했습니다. (${total}건)`
        : "백업할 키가 없습니다.",
    );
  }

  const roleOf = (ref: string) =>
    registry.find((e) => e.ref === ref)?.role ?? "received";

  // 키 백업은 이 기기에서 초대장을 만든 사람(role='made')에게만 노출
  const isMakerDevice = registry.some((e) => e.role === "made");

  const isHidden = (ref: string) =>
    registry.find((e) => e.ref === ref)?.hidden === true;

  // 역할 탭 필터링 — 초대한/초대받은 분리
  const madeCount = registry.filter((e) => e.role === "made").length;
  const receivedCount = registry.length - madeCount;
  const wantMade = listTab === "made";
  const tabItems = items.filter(
    (i) => (roleOf(i.ref) === "made") === wantMade,
  );
  const visibleItems = tabItems.filter((i) => !isHidden(i.ref));
  const hiddenItems = tabItems.filter((i) => isHidden(i.ref));

  return (
    <div>
      {/* 상위 탭 — 초대장 / 인사 카드 */}
      <div className="mb-3 flex gap-2">
        {(
          [
            ["invite", "초대장"],
            ["card", "💌 카드"],
          ] as const
        ).map(([tab, label]) => (
          <button
            key={tab}
            onClick={() => setMainTab(tab)}
            className={`flex-1 rounded-lg border px-2 py-2.5 text-sm font-extrabold ${
              mainTab === tab
                ? tab === "card"
                  ? "border-rose-500 bg-rose-500 text-white"
                  : "border-neutral-900 bg-neutral-900 text-white dark:border-neutral-100 dark:bg-neutral-100 dark:text-neutral-900"
                : "border-neutral-200 bg-white text-neutral-500 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-400"
            }`}
          >
            {label}
          </button>
        ))}
      </div>

      {mainTab === "card" ? (
        <CardListSection />
      ) : (
      <>
      {/* 역할 탭 — 초대한/초대받은 초대장 분리 + 관리자 모드(...) */}
      <div className="mb-3 flex gap-2">
        {(
          [
            ["made", "초대한 초대장", madeCount],
            ["received", "초대받은 초대장", receivedCount],
          ] as const
        ).map(([tab, label, count]) => (
          <button
            key={tab}
            onClick={() => setListTab(tab)}
            className={`flex-1 rounded-lg border px-2 py-2 text-xs font-bold ${
              listTab === tab
                ? "border-neutral-900 bg-neutral-900 text-white dark:border-neutral-100 dark:bg-neutral-100 dark:text-neutral-900"
                : "border-neutral-200 bg-white text-neutral-500 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-400"
            }`}
          >
            {label} {count}
          </button>
        ))}
        <button
          onClick={() => {
            setMasterMessage(null);
            setShowAdminModal(true);
          }}
          aria-label="관리자 모드"
          className={`shrink-0 rounded-lg border px-3 text-sm font-bold ${
            masterToken
              ? "border-yellow-400 bg-yellow-100 text-yellow-700 dark:border-yellow-700 dark:bg-yellow-900/40 dark:text-yellow-400"
              : "border-neutral-200 bg-white text-neutral-500 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-400"
          }`}
        >
          ···
        </button>
      </div>

      {/* 관리자 모드 팝업 — 토큰 입력 / 활성화 시 전체 삭제·해제 */}
      {showAdminModal && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4"
          onClick={() => setShowAdminModal(false)}
        >
          <div
            className="w-full max-w-sm rounded-xl border border-neutral-200 bg-white p-4 shadow-xl dark:border-neutral-700 dark:bg-neutral-900"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="mb-3 flex items-center justify-between">
              <p className="text-sm font-bold">
                {masterToken ? "관리자 모드" : "관리자 키 입력"}
              </p>
              <button
                onClick={() => setShowAdminModal(false)}
                className="text-neutral-400"
                aria-label="닫기"
              >
                ✕
              </button>
            </div>

            {masterToken ? (
              <div className="space-y-3">
                <p className="text-xs text-neutral-500">
                  관리자 모드가 활성화되어 있습니다. 모든 초대장을 수정/삭제할 수
                  있습니다.
                </p>
                <button
                  onClick={deleteAll}
                  disabled={deleteAllPending}
                  className="w-full rounded-md bg-red-600 py-2 text-sm font-bold text-white disabled:opacity-40"
                >
                  {deleteAllPending ? "삭제 중..." : "전체 삭제"}
                </button>
                <button
                  onClick={() => {
                    lock();
                    setShowAdminModal(false);
                  }}
                  className="w-full rounded-md border border-neutral-300 py-2 text-sm font-bold dark:border-neutral-600"
                >
                  관리자 모드 해제
                </button>
                {masterMessage && (
                  <p className="text-xs text-neutral-500">{masterMessage}</p>
                )}
              </div>
            ) : (
              <div className="space-y-2">
                <input
                  type="password"
                  value={masterInput}
                  onChange={(e) => setMasterInput(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === "Enter") unlock();
                  }}
                  placeholder="관리자 키 또는 마스터 암호"
                  className={`${input} py-2 text-sm`}
                  autoFocus
                />
                <p className="text-[11px] leading-snug text-neutral-400">
                  한 번 입력하면 모든 초대장을 관리할 수 있습니다. (수정/삭제/전체
                  삭제용)
                </p>
                {masterMessage && (
                  <p className="text-xs text-red-500">{masterMessage}</p>
                )}
                <button
                  onClick={unlock}
                  disabled={masterPending}
                  className="w-full rounded-md bg-yellow-400 py-2 text-sm font-bold text-neutral-900 disabled:opacity-40"
                >
                  {masterPending ? "..." : "인증"}
                </button>
              </div>
            )}
          </div>
        </div>
      )}

      {/* 키 백업 — 초대한 초대장이 있는 탭 + 만든 사람 기기에서만 노출 */}
      {listTab === "made" && isMakerDevice && (
      <div className="mb-3 rounded-lg border border-neutral-200 p-2.5 dark:border-neutral-700">
        <div className="flex items-center justify-between gap-2">
          <div className="min-w-0">
            <p className="text-xs font-bold text-neutral-700 dark:text-neutral-200">
              🔑 키 백업
            </p>
            <p className="mt-0.5 text-[11px] leading-snug text-neutral-400">
              이 기기의 암호화 키·관리 토큰·초대장 목록을 JSON으로 저장합니다.
              기기를 바꾸기 전에 반드시 백업하세요.
            </p>
          </div>
          <button
            onClick={exportKeys}
            className="shrink-0 rounded-md bg-neutral-800 px-3 py-1.5 text-xs font-bold text-white dark:bg-neutral-200 dark:text-neutral-900"
          >
            백업
          </button>
        </div>
        {backupMsg && (
          <p className="mt-1.5 text-[11px] text-neutral-500">{backupMsg}</p>
        )}
      </div>
      )}

      {loading ? (
        <p className="rounded-lg border border-dashed border-neutral-300 p-6 text-center text-sm text-neutral-500 dark:border-neutral-700">
          불러오는 중...
        </p>
      ) : visibleItems.length === 0 ? (
        <p className="rounded-lg border border-dashed border-neutral-300 p-6 text-center text-sm text-neutral-500 dark:border-neutral-700">
          {hiddenItems.length > 0
            ? "표시 중인 초대장이 없습니다. 아래 '숨긴 초대장'에서 복원하세요."
            : listTab === "made"
              ? "초대한 초대장이 없습니다. 초대장을 만들면 여기에 표시됩니다."
              : "초대받은 초대장이 없습니다. 초대장 링크를 열면 여기에 자동으로 저장됩니다."}
        </p>
      ) : (
        <ul className="space-y-3">
          {visibleItems.map((item) => (
            <InvitationCard
              key={item.id}
              item={item}
              masterToken={masterToken}
              role={roleOf(item.ref)}
              isMaker={roleOf(item.ref) === "made"}
              onHide={() => hide(item.ref)}
              onDeleted={() => purge(item.ref)}
              onLockedChange={(locked) =>
                setItems((prev) =>
                  prev.map((p) => (p.id === item.id ? { ...p, locked } : p)),
                )
              }
            />
          ))}
        </ul>
      )}

      {/* 숨긴 초대장 — 펼치면 복원 가능 */}
      {hiddenItems.length > 0 && (
        <div className="mt-3 rounded-lg border border-neutral-200 dark:border-neutral-700">
          <button
            onClick={() => setShowHidden((v) => !v)}
            className="flex w-full items-center justify-between px-3 py-2.5 text-sm font-bold text-neutral-500 dark:text-neutral-400"
          >
            숨긴 초대장 {hiddenItems.length}개
            <span className="text-xs">{showHidden ? "▴" : "▾"}</span>
          </button>
          {showHidden && (
            <ul className="divide-y divide-neutral-100 border-t border-neutral-100 dark:divide-neutral-800 dark:border-neutral-800">
              {hiddenItems.map((item) => (
                <HiddenCard
                  key={item.id}
                  item={item}
                  onRestore={() => restore(item.ref)}
                />
              ))}
            </ul>
          )}
        </div>
      )}
      </>
      )}
    </div>
  );
}

/// 숨긴 초대장 카드 — 제목/일시 + 다시 표시 버튼
function HiddenCard({
  item,
  onRestore,
}: {
  item: RegistryListItem;
  onRestore: () => void;
}) {
  const when = new Date(item.eventAt).toLocaleString("ko-KR", {
    month: "long",
    day: "numeric",
    weekday: "short",
    hour: "numeric",
    minute: "2-digit",
  });
  return (
    <li className="flex items-center gap-3 px-3 py-2.5">
      <div className="min-w-0 flex-1">
        <a
          href={`/i/${encodeURI(item.ref)}`}
          className="block truncate text-sm font-bold text-neutral-700 dark:text-neutral-200"
        >
          {item.title}
        </a>
        <p className="truncate text-xs text-neutral-400">
          {when}
          {item.placeName ? ` · ${item.placeName}` : ""}
        </p>
      </div>
      <button
        onClick={onRestore}
        className="shrink-0 rounded-md border border-neutral-300 px-3 py-1.5 text-xs font-bold text-neutral-600 dark:border-neutral-600 dark:text-neutral-300"
      >
        다시 표시
      </button>
    </li>
  );
}

function InvitationCard({
  item,
  masterToken,
  role,
  isMaker,
  onHide,
  onDeleted,
  onLockedChange,
}: {
  item: RegistryListItem;
  masterToken: string | null;
  role: "made" | "received";
  isMaker: boolean;
  onHide: () => void;
  onDeleted: () => void;
  onLockedChange: (locked: boolean) => void;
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
          <p className="truncate text-sm font-bold">
            {item.title}
            {item.locked && (
              <span className="ml-1 rounded bg-neutral-200 px-1 py-0.5 text-[10px] font-bold text-neutral-600 dark:bg-neutral-700 dark:text-neutral-300">
                🔒 잠김
              </span>
            )}
            {item.noticeCount > 0 && (
              <span className="ml-1 rounded bg-yellow-100 px-1 py-0.5 text-[10px] font-bold text-yellow-800 dark:bg-yellow-900/50 dark:text-yellow-300">
                📢 공지 {item.noticeCount}
              </span>
            )}
          </p>
          <p className="truncate text-xs text-neutral-500">
            {when}
            {item.placeName ? ` · ${item.placeName}` : ""}
          </p>
          <p className="mt-0.5 text-xs text-neutral-400">
            {role === "made" ? "내가 만든 초대장" : "받음"} · 참석 {item.attendCount}/
            {item.capacity}
            {item.shareCount > 0 && ` · 공유 ${item.shareCount}`}
          </p>
          {item.noticeCount > 0 && item.latestNotice && (
            <p className="mt-0.5 truncate text-xs text-yellow-700 dark:text-yellow-400">
              📢 {item.latestNotice}
            </p>
          )}
        </div>
        <span className="shrink-0 text-xs text-neutral-400">›</span>
      </a>
      <div className="border-t border-neutral-100 px-2.5 py-1.5 dark:border-neutral-800">
        <div className="flex items-center gap-3">
          {isMaker && (
            <button
              onClick={() => setExpanded((v) => !v)}
              className="text-xs font-medium text-neutral-400"
            >
              {expanded ? "관리 접기" : "관리 (수정/삭제)"}
            </button>
          )}
          <button
            onClick={onHide}
            className="text-xs font-medium text-neutral-400"
          >
            목록에서 숨기기
          </button>
        </div>
        {expanded && (
          <AdminControls
            item={item}
            masterToken={masterToken}
            isMaker={isMaker}
            onChanged={onLockedChange}
            onDeleted={onDeleted}
          />
        )}
      </div>
    </li>
  );
}

function AdminControls({
  item,
  masterToken,
  isMaker,
  onChanged,
  onDeleted,
}: {
  item: RegistryListItem;
  masterToken: string | null;
  isMaker: boolean;
  onChanged: (locked: boolean) => void;
  onDeleted: () => void;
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
    setMessage("초대자 토큰이 저장되었습니다.");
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
        setMessage("초대자 토큰이 올바르지 않습니다.");
      } else if (result.reason === "invalid") {
        setMessage("필수 항목(제목/일시/정원)을 확인해주세요.");
      } else {
        setMessage(result.message ?? "수정에 실패했습니다.");
      }
    });
  }

  function toggleLock() {
    if (!authToken) {
      setMessage("초대자 토큰을 입력해주세요.");
      return;
    }
    startTransition(async () => {
      const result = await setInvitationLocked(item.ref, authToken, !item.locked);
      if (result.ok) {
        onChanged(!item.locked);
        setMessage(item.locked ? "잠금이 해제되었습니다." : "링크가 잠겼습니다.");
      } else if (result.reason === "unauthorized") {
        setMessage("초대자 토큰이 올바르지 않습니다.");
      } else {
        setMessage(result.message ?? "처리에 실패했습니다.");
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
        onDeleted();
      } else if (result.reason === "unauthorized") {
        setMessage("초대자 토큰이 올바르지 않습니다.");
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
              placeholder="초대자 토큰"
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
          onClick={toggleLock}
          disabled={pending}
          className="flex-1 rounded-md border border-neutral-300 py-2 text-sm font-bold disabled:opacity-40 dark:border-neutral-600"
        >
          {item.locked ? "잠금 해제" : "링크 잠금"}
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
          {/* 인사말 대량 복사 — 초대장을 만든 사람에게만 표시 */}
          {isMaker && <GreetingCopy item={item} />}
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

// 인사말 기본 템플릿 — 사용자 수정 가능 (관리자 패널과 동일 구성)
function buildGreeting(item: RegistryListItem): string {
  return [
    `${item.title} 모임에 초대합니다!`,
    "",
    `일시: ${new Date(item.eventAt).toLocaleString("ko-KR", {
      month: "long",
      day: "numeric",
      weekday: "short",
      hour: "numeric",
      minute: "2-digit",
    })}`,
    item.placeName ? `장소: ${item.placeName}` : null,
    item.description ? `안내: ${item.description}` : null,
    "",
    "참석 여부를 알려주세요 🙏",
  ]
    .filter((l): l is string => l !== null)
    .join("\n");
}

/// 카카오톡 대량전송을 위한 인사말 복사 — 만든 사람에게만 표시 (수정 화면 하단)
function GreetingCopy({ item }: { item: RegistryListItem }) {
  const [text, setText] = useState(() => buildGreeting(item));
  const [copied, setCopied] = useState(false);
  // AI 추천 인사말 — 마지막 삽입 문구 교체용 + 자동 입력 판별용 기본/자동값
  const initialText = useRef(text);
  const textAuto = useRef<string | null>(null);
  const lastGreeting = useRef<string | null>(null);

  const applyGreeting = (phrase: string): string => {
    const base = removeGreeting(text, lastGreeting.current);
    lastGreeting.current = phrase;
    const next = insertGreeting(base, phrase);
    setText(next);
    return next;
  };
  const autoGreeting = (phrase: string) => {
    if (text === initialText.current || text === textAuto.current) {
      textAuto.current = applyGreeting(phrase);
    }
  };

  async function copy() {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2000);
    } catch {
      // 클립보드 권한 실패 시 무시
    }
  }

  return (
    <div className="mt-3 rounded-md border border-neutral-200 p-2 dark:border-neutral-700">
      <p className="text-xs font-bold text-neutral-600 dark:text-neutral-300">
        카카오톡 대량전송을 위한 인사말 복사
      </p>
      <GreetingSuggest
        context={`${item.title} ${item.description ?? ""}`.trim() || "모임"}
        onPick={applyGreeting}
        onAutoPick={autoGreeting}
      />
      <textarea
        value={text}
        onChange={(e) => setText(e.target.value)}
        rows={7}
        className="mt-2 w-full rounded-md border border-neutral-300 bg-white px-2 py-1.5 text-xs dark:border-neutral-600 dark:bg-neutral-900"
      />
      <button
        type="button"
        onClick={copy}
        className="mt-2 w-full rounded-md bg-neutral-800 py-2 text-xs font-bold text-white dark:bg-neutral-200 dark:text-neutral-900"
      >
        {copied ? "복사됨 ✓" : "인사말 복사"}
      </button>
    </div>
  );
}
