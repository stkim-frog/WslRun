"use client";

import { useRouter } from "next/navigation";
import { useEffect, useState, useTransition } from "react";
import {
  addInvitationCapacity,
  resetResponses,
  rescheduleInvitation,
  updateInvitationImage,
} from "../../actions";
import { ImageField } from "../../image-field";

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
}: {
  invitationId: string;
  adminToken: string;
  title: string;
  eventAt: string;
  capacity: number;
  isFull: boolean;
  isPast: boolean;
}) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();
  const [message, setMessage] = useState<string | null>(null);
  const [newEventAt, setNewEventAt] = useState(() => toLocalInput(eventAt));
  const [addCount, setAddCount] = useState(2);

  // 유효한 관리자 토큰을 localStorage에 저장 — /list 페이지의 수정/삭제에서 재사용
  useEffect(() => {
    window.localStorage.setItem(`wslrun_admin:${invitationId}`, adminToken);
  }, [invitationId, adminToken]);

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
        setMessage("관리자 토큰이 올바르지 않습니다.");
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
      <h2 className="text-sm font-bold text-red-600 dark:text-red-400">관리자</h2>
      <p className="mt-1 text-xs text-neutral-500">
        이 링크는 관리자 전용입니다. 외부에 공유하지 마세요.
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
