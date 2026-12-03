"use client";

import { useState, useTransition } from "react";
import { submitResponse } from "../../actions";

// 응답에 사용한 이름 저장 (추천 모임 기능용, 최신순 20개) — 앱 responded_names와 동일 규칙
const RESPONDED_NAMES_KEY = "wslrun_responded_names";

function recordRespondedName(name: string) {
  try {
    const raw = window.localStorage.getItem(RESPONDED_NAMES_KEY);
    const list: string[] = raw ? (JSON.parse(raw) as string[]) : [];
    const next = [name, ...list.filter((n) => n !== name)].slice(0, 20);
    window.localStorage.setItem(RESPONDED_NAMES_KEY, JSON.stringify(next));
  } catch {
    // 저장 실패는 추천 기능에만 영향 — 무시
  }
}

export function RespondForm({
  invitationId,
  disabled,
  defaultName,
  invitedVia,
}: {
  invitationId: string;
  disabled: boolean;
  defaultName: string;
  invitedVia?: string | null;
}) {
  const [name, setName] = useState(defaultName);
  const [pending, startTransition] = useTransition();
  const [message, setMessage] = useState<string | null>(null);

  function respond(status: "attend" | "decline" | "maybe") {
    if (!name.trim()) {
      setMessage("이름을 입력해주세요.");
      return;
    }
    setMessage(null);
    startTransition(async () => {
      const result = await submitResponse(
        invitationId,
        name.trim(),
        status,
        invitedVia,
      );
      if (result.ok) {
        recordRespondedName(name.trim());
        setMessage("응답이 기록되었습니다.");
      } else if (result.reason === "full") {
        setMessage("정원이 마감되었습니다.");
      } else {
        setMessage(result.message ?? "응답 처리에 실패했습니다.");
      }
    });
  }

  return (
    <section className="mt-4">
      <label className="mb-1 block text-sm font-medium" htmlFor="guest_name">
        이름
      </label>
      <input
        id="guest_name"
        value={name}
        onChange={(e) => setName(e.target.value)}
        placeholder="이름을 입력하세요"
        className="mb-2 w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-base dark:border-neutral-700 dark:bg-neutral-900"
      />
      <div className="grid grid-cols-3 gap-2">
        <button
          onClick={() => respond("attend")}
          disabled={disabled || pending}
          className="rounded-md bg-yellow-400 py-3 font-bold text-neutral-900 active:bg-yellow-500 disabled:opacity-40"
        >
          참석
        </button>
        <button
          onClick={() => respond("maybe")}
          disabled={pending}
          className="rounded-md border border-neutral-300 py-3 font-bold dark:border-neutral-600"
        >
          미정
        </button>
        <button
          onClick={() => respond("decline")}
          disabled={pending}
          className="rounded-md border border-neutral-300 py-3 font-bold dark:border-neutral-600"
        >
          불참
        </button>
      </div>
      {message && (
        <p className="mt-2 text-center text-sm text-neutral-600 dark:text-neutral-400">
          {message}
        </p>
      )}
      {disabled && (
        <p className="mt-2 text-center text-sm text-red-500">정원이 마감되었습니다.</p>
      )}
    </section>
  );
}
