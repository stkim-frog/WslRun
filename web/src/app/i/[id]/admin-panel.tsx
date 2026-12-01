"use client";

import { useEffect, useState, useTransition } from "react";
import { resetResponses } from "../../actions";

export function AdminPanel({
  invitationId,
  adminToken,
}: {
  invitationId: string;
  adminToken: string;
}) {
  const [pending, startTransition] = useTransition();
  const [message, setMessage] = useState<string | null>(null);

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

  return (
    <section className="mt-6 rounded-lg border border-red-200 p-3 dark:border-red-900">
      <h2 className="text-sm font-bold text-red-600 dark:text-red-400">관리자</h2>
      <p className="mt-1 text-xs text-neutral-500">
        이 링크는 관리자 전용입니다. 외부에 공유하지 마세요.
      </p>
      <button
        onClick={reset}
        disabled={pending}
        className="mt-2 w-full rounded-md border border-red-300 py-2 text-sm font-bold text-red-600 disabled:opacity-40 dark:border-red-800 dark:text-red-400"
      >
        {pending ? "초기화 중..." : "참석 인원 전체 초기화"}
      </button>
      {message && <p className="mt-2 text-center text-sm">{message}</p>}
    </section>
  );
}
