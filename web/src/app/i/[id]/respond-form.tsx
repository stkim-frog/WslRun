"use client";

import { useState, useTransition } from "react";
import { submitResponse } from "../../actions";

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

  // 공유 링크의 유입 추적 — 카카오 스크랩 호환을 위해 ?ref= 대신 #ref= 프래그먼트 사용
  function hashRef(): string | null {
    const m = window.location.hash.match(/ref=([^&]+)/);
    return m ? decodeURIComponent(m[1]) : null;
  }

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
        hashRef() ?? invitedVia,
      );
      if (result.ok) {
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
