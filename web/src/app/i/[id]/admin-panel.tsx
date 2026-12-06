"use client";

import { useRouter } from "next/navigation";
import { useEffect, useRef, useState, useTransition } from "react";
import {
  addInvitationCapacity,
  resetResponses,
  rescheduleInvitation,
  setInvitationLocked,
  setResponsePubkey,
  updateInvitationImage,
} from "../../actions";
import { ImageField } from "../../image-field";
import {
  GreetingSuggest,
  insertGreeting,
  removeGreeting,
} from "../../greeting-suggest";
import {
  adoptPendingResponseKey,
  decryptResponse,
  generateResponseKeyPair,
  getResponsePrivateJwk,
  saveResponsePrivateJwk,
  type ResponsePayload,
} from "@/lib/resp-crypto";

export interface AdminResponseRow {
  guest_name: string | null;
  status: string | null;
  ciphertext: string | null;
  rsvp_status: string | null;
  created_at: string;
}

const RSVP_LABEL: Record<string, string> = {
  attend: "참석",
  maybe: "미정",
  decline: "불참",
};

// ISO 시각 → datetime-local input 값 (로컬 시간대)
function toLocalInput(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "";
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

export function AdminPanel({
  invitationId,
  adminToken,
  title,
  eventAt,
  capacity,
  isFull,
  isPast,
  responsePubkey,
  locked = false,
  responses,
  placeName,
  placeImageUrl,
  description,
}: {
  invitationId: string;
  adminToken: string;
  shareUrl?: string;
  title: string;
  eventAt: string;
  capacity: number;
  isFull: boolean;
  isPast: boolean;
  responsePubkey?: string | null;
  locked?: boolean;
  responses?: AdminResponseRow[];
  placeName?: string | null;
  placeImageUrl?: string | null;
  description?: string | null;
}) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  const [message, setMessage] = useState<string | null>(null);
  const [newEventAt, setNewEventAt] = useState(() => toLocalInput(eventAt));
  const [addCount, setAddCount] = useState(2);

  // 인사말 복사 — 기본 템플릿, 사용자 수정 가능 (REQ-035 ⑰)
  const [greeting, setGreeting] = useState(() =>
    [
      `${title} 모임에 초대합니다!`,
      "",
      `일시: ${new Date(eventAt).toLocaleString("ko-KR", {
        month: "long",
        day: "numeric",
        weekday: "short",
        hour: "numeric",
        minute: "2-digit",
      })}`,
      placeName ? `장소: ${placeName}` : null,
      description ? `안내: ${description}` : null,
      "",
      "참석 여부를 알려주세요 🙏",
    ]
      .filter((l) => l !== null)
      .join("\n"),
  );
  const [copied, setCopied] = useState(false);

  // AI 추천 인사말 — 마지막 삽입 문구 교체용 + 자동 입력 판별용 기본/자동값
  const initialGreeting = useRef(greeting);
  const greetingAuto = useRef<string | null>(null);
  const lastGreeting = useRef<string | null>(null);

  const applyGreeting = (phrase: string): string => {
    const base = removeGreeting(greeting, lastGreeting.current);
    lastGreeting.current = phrase;
    const next = insertGreeting(base, phrase);
    setGreeting(next);
    return next;
  };
  // 인사말이 기본 템플릿 또는 이전 AI 자동값일 때만 첫 문구 자동 삽입
  const autoGreeting = (phrase: string) => {
    if (
      greeting === initialGreeting.current ||
      greeting === greetingAuto.current
    ) {
      greetingAuto.current = applyGreeting(phrase);
    }
  };

  async function copyGreeting() {
    try {
      await navigator.clipboard.writeText(greeting);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2000);
    } catch {
      setMessage("복사에 실패했습니다.");
    }
  }

  // 유효한 관리자 토큰을 localStorage에 저장 — /list 페이지의 수정/삭제에서 재사용
  useEffect(() => {
    window.localStorage.setItem(`wslrun_admin:${invitationId}`, adminToken);
  }, [invitationId, adminToken]);

  // 응답 E2EE — 생성 직후 pending 키를 이 초대장 ref로 이관, 복호화 키 상태 확인
  const [hasRespKey, setHasRespKey] = useState(false);
  const [decrypted, setDecrypted] = useState<
    Map<number, ResponsePayload | null>
  >(new Map());
  const [keyBusy, setKeyBusy] = useState(false);

  useEffect(() => {
    adoptPendingResponseKey(invitationId);
    const t = window.setTimeout(
      () => setHasRespKey(getResponsePrivateJwk(invitationId) !== null),
      0,
    );
    return () => window.clearTimeout(t);
  }, [invitationId]);

  useEffect(() => {
    let cancelled = false;
    (async () => {
      const jwk = getResponsePrivateJwk(invitationId);
      const entries = await Promise.all(
        (responses ?? []).map(async (r, i) => {
          if (!jwk || !r.ciphertext) return [i, null] as const;
          return [i, await decryptResponse(jwk, r.ciphertext)] as const;
        }),
      );
      if (!cancelled) setDecrypted(new Map(entries));
    })();
    return () => {
      cancelled = true;
    };
  }, [invitationId, responses]);

  // 레거시 초대장(공개키 없음) — 관리자 기기에서 키쌍 생성 후 공개키 등록
  function registerRespKey() {
    setKeyBusy(true);
    startTransition(async () => {
      try {
        const { privateJwk, publicB64 } = await generateResponseKeyPair();
        saveResponsePrivateJwk(invitationId, privateJwk);
        const result = await setResponsePubkey(
          invitationId,
          adminToken,
          publicB64,
        );
        if (result.ok) {
          setHasRespKey(true);
          setMessage("응답 암호화가 활성화되었습니다. 이후 응답부터 암호화됩니다.");
          router.refresh();
        } else {
          setMessage("암호화 키 등록에 실패했습니다.");
        }
      } finally {
        setKeyBusy(false);
      }
    });
  }

  // 링크 잠금/해제 — 일시 비활성화(데이터 보존), 영구 삭제와 분리
  function toggleLock() {
    startTransition(async () => {
      const result = await setInvitationLocked(
        invitationId,
        adminToken,
        !locked,
      );
      setMessage(
        result.ok
          ? locked
            ? "잠금이 해제되었습니다."
            : "링크가 잠겼습니다. 초대받은 사람은 더 이상 열 수 없습니다."
          : "잠금 처리에 실패했습니다. (마이그레이션 확인)",
      );
      if (result.ok) router.refresh();
    });
  }

  function reset() {
    if (!window.confirm("모든 참석/불참/미정 응답을 삭제하고 정원을 초기화합니다. 계속할까요?")) {
      return;
    }
    startTransition(async () => {
      const result = await resetResponses(invitationId, adminToken);
      setMessage(result.ok ? "응답이 초기화되었습니다." : "초기화에 실패했습니다.");
    });
  }

  function reschedule() {
    if (!newEventAt) {
      setMessage("일시를 선택해주세요.");
      return;
    }
    startTransition(async () => {
      const result = await rescheduleInvitation(
        invitationId,
        adminToken,
        new Date(newEventAt).toISOString(),
      );
      setMessage(result.ok ? "일시가 변경되었습니다." : "일시 변경에 실패했습니다.");
    });
  }

  function addCapacity() {
    startTransition(async () => {
      const result = await addInvitationCapacity(
        invitationId,
        adminToken,
        addCount,
      );
      setMessage(
        result.ok ? `정원이 ${addCount}석 추가되었습니다.` : "정원 추가에 실패했습니다.",
      );
    });
  }

  function submitImage(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const fd = new FormData(e.currentTarget);
    startTransition(async () => {
      const result = await updateInvitationImage(invitationId, adminToken, fd);
      if (result.ok) {
        setMessage("장소 사진이 변경되었습니다.");
        router.refresh();
      } else if (result.reason === "unauthorized") {
        setMessage("초대자 토큰이 올바르지 않습니다.");
      } else if (result.reason === "no_image") {
        setMessage("변경할 사진을 선택해주세요.");
      } else if (result.reason === "image_type") {
        setMessage("지원하지 않는 이미지 형식입니다.");
      } else if (result.reason === "image_size") {
        setMessage("이미지 파일은 15MB 이하여야 합니다.");
      } else if (result.reason === "upload") {
        setMessage("이미지 업로드에 실패했습니다.");
      } else {
        setMessage(result.message ?? "사진 변경에 실패했습니다.");
      }
    });
  }

  return (
    <section className="mt-6 rounded-lg border border-red-200 p-3 dark:border-red-900">
      <h2 className="text-sm font-bold text-red-600 dark:text-red-400">초대자</h2>
      <p className="mt-1 text-xs text-neutral-500">
        이 링크는 초대자 전용입니다. 외부에 공유하지 마세요.
      </p>

      {isPast && (
        <div className="mt-3 rounded-md border border-amber-200 p-2 dark:border-amber-900">
          <p className="text-xs font-bold text-amber-600 dark:text-amber-400">
            예약 시간이 지났습니다
          </p>
          <div className="mt-2 flex gap-2">
            <input
              type="datetime-local"
              value={newEventAt}
              onChange={(e) => setNewEventAt(e.target.value)}
              className="min-w-0 flex-1 rounded-md border border-neutral-300 bg-white px-2 py-1.5 text-sm dark:border-neutral-700 dark:bg-neutral-900"
            />
            <button
              onClick={reschedule}
              disabled={pending}
              className="shrink-0 rounded-md bg-amber-500 px-3 py-1.5 text-sm font-bold text-white disabled:opacity-40"
            >
              다시 설정
            </button>
          </div>
        </div>
      )}

      {isFull && (
        <div className="mt-3 rounded-md border border-red-200 p-2 dark:border-red-900">
          <p className="text-xs font-bold text-red-600 dark:text-red-400">
            정원이 마감되었습니다 ({capacity}석)
          </p>
          <div className="mt-2 flex gap-2">
            <input
              type="number"
              min={1}
              max={100}
              value={addCount}
              onChange={(e) => setAddCount(Number(e.target.value))}
              className="w-20 rounded-md border border-neutral-300 bg-white px-2 py-1.5 text-sm dark:border-neutral-700 dark:bg-neutral-900"
            />
            <span className="self-center text-sm text-neutral-500">석 추가</span>
            <button
              onClick={addCapacity}
              disabled={pending}
              className="ml-auto shrink-0 rounded-md bg-red-500 px-3 py-1.5 text-sm font-bold text-white disabled:opacity-40"
            >
              정원 추가
            </button>
          </div>
        </div>
      )}

      {/* AI 생성 이미지(place-images/ai/)는 사진 변경 UI를 숨긴다 */}
      {!placeImageUrl?.includes("/place-images/ai/") && (
      <div className="mt-3 rounded-md border border-neutral-200 p-2 dark:border-neutral-700">
        <p className="text-xs font-bold text-neutral-600 dark:text-neutral-300">
          장소 사진 변경
        </p>
        <form onSubmit={submitImage} className="mt-2 space-y-2">
          <label
            htmlFor="admin-place-image"
            className="block text-xs font-medium text-neutral-500"
          >
            새 사진 (선택 시에만 업로드)
          </label>
          <ImageField
            id="admin-place-image"
            keyStorageRef={invitationId}
            title={title}
            className="w-full text-sm"
          />
          <button
            type="submit"
            disabled={pending}
            className="w-full rounded-md border border-neutral-300 py-2 text-sm font-bold disabled:opacity-40 dark:border-neutral-600"
          >
            {pending ? "처리 중..." : "사진 변경"}
          </button>
        </form>
      </div>
      )}

      {/* 응답 현황 — E2EE 복호화는 이 기기의 개인키로만 가능 */}
      {!responsePubkey || (responses?.length ?? 0) > 0 ? (
        <div className="mt-3 rounded-md border border-neutral-200 p-2 dark:border-neutral-700">
          <p className="text-xs font-bold text-neutral-600 dark:text-neutral-300">
            응답 목록 ({responses?.length ?? 0})
          </p>

          {!responsePubkey ? (
            <div className="mt-2">
              <p className="text-xs text-neutral-500">
                이 초대장은 응답 암호화가 꺼져 있습니다 (평문 저장).
              </p>
              <button
                onClick={registerRespKey}
                disabled={pending || keyBusy}
                className="mt-2 w-full rounded-md bg-neutral-800 py-2 text-xs font-bold text-white disabled:opacity-40 dark:bg-neutral-200 dark:text-neutral-900"
              >
                {keyBusy ? "처리 중..." : "응답 암호화 활성화"}
              </button>
            </div>
          ) : !hasRespKey ? (
            <p className="mt-2 text-xs text-amber-600 dark:text-amber-400">
              ⚠️ 이 기기에 복호화 키가 없습니다. 초대장을 만든 기기에서만
              응답 내용을 볼 수 있습니다.
            </p>
          ) : (
            <ul className="mt-2 max-h-64 space-y-1 overflow-y-auto">
              {(responses ?? []).map((r, i) => {
                const d = decrypted.get(i);
                const plain =
                  d ??
                  (r.guest_name
                    ? { a: r.guest_name, s: (r.status ?? "maybe") as "attend" | "decline" | "maybe" }
                    : null);
                return (
                  <li
                    key={i}
                    className="rounded bg-neutral-50 px-2 py-1.5 text-xs dark:bg-neutral-800"
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="truncate font-medium">
                        {plain ? plain.a : r.ciphertext ? "(복호화 실패)" : "—"}
                      </span>
                      <span className="shrink-0 text-neutral-500">
                        {plain
                          ? RSVP_LABEL[plain.s] ?? plain.s
                          : RSVP_LABEL[r.rsvp_status ?? ""] ?? ""}
                        {" · "}
                        {new Date(r.created_at).toLocaleString("ko-KR", {
                          month: "numeric",
                          day: "numeric",
                          hour: "2-digit",
                          minute: "2-digit",
                        })}
                      </span>
                    </div>
                    {d?.m && (
                      <p className="mt-0.5 text-neutral-600 dark:text-neutral-400">
                        💬 {d.m}
                      </p>
                    )}
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      ) : null}

      {/* 인사말 복사 — 카톡 수동 전송용, 링크 자동 포함 + 수정 가능 */}
      <div className="mt-3 rounded-md border border-neutral-200 p-2 dark:border-neutral-700">
        <p className="text-xs font-bold text-neutral-600 dark:text-neutral-300">
          카카오톡 대량전송을 위한 인사말 복사
        </p>
        <GreetingSuggest
          context={`${title} ${description ?? ""}`.trim() || "모임"}
          onPick={applyGreeting}
          onAutoPick={autoGreeting}
        />
        <textarea
          value={greeting}
          onChange={(e) => setGreeting(e.target.value)}
          rows={7}
          className="mt-2 w-full rounded-md border border-neutral-300 bg-white px-2 py-1.5 text-xs dark:border-neutral-600 dark:bg-neutral-900"
        />
        <button
          onClick={copyGreeting}
          className="mt-2 w-full rounded-md bg-neutral-800 py-2 text-xs font-bold text-white dark:bg-neutral-200 dark:text-neutral-900"
        >
          {copied ? "복사됨 ✓" : "인사말 복사"}
        </button>
      </div>

      <div className="mt-3 flex gap-2">
        <button
          onClick={toggleLock}
          disabled={pending}
          className="flex-1 rounded-md border border-amber-300 py-2 text-sm font-bold text-amber-700 disabled:opacity-40 dark:border-amber-800 dark:text-amber-400"
        >
          {locked ? "🔓 잠금 해제" : "🔒 링크 잠금"}
        </button>
      </div>
      {locked && (
        <p className="mt-2 text-xs text-amber-600 dark:text-amber-400">
          현재 링크가 잠겨 있습니다. 해제 전까지 방문자에게 잠금 안내가 표시됩니다.
        </p>
      )}

      <button
        onClick={reset}
        disabled={pending}
        className="mt-3 w-full rounded-md border border-red-300 py-2 text-sm font-bold text-red-600 disabled:opacity-40 dark:border-red-800 dark:text-red-400"
      >
        {pending ? "처리 중..." : "참석 인원 전체 초기화"}
      </button>
      {message && <p className="mt-2 text-center text-sm">{message}</p>}
    </section>
  );
}
