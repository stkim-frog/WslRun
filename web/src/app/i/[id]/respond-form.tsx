"use client";

import { useEffect, useState, useTransition } from "react";
import { submitEncryptedResponse, submitResponse } from "../../actions";
import {
  encryptResponse,
  getOrCreateRespondentKey,
} from "@/lib/resp-crypto";
import { getRegistry } from "@/lib/registry";

export function RespondForm({
  invitationId,
  disabled,
  defaultName,
  invitedVia,
  responsePubkey,
}: {
  invitationId: string;
  disabled: boolean;
  defaultName: string;
  invitedVia?: string | null;
  responsePubkey?: string | null;
}) {
  const [name, setName] = useState(defaultName);
  const [msg, setMsg] = useState("");
  const [picked, setPicked] = useState<"attend" | "decline" | "maybe" | null>(
    null,
  );
  const [pending, startTransition] = useTransition();
  const [message, setMessage] = useState<string | null>(null);
  // 만든 사람(role='made')에게는 응답 폼 숨김 — 본인 초대에 응답 불필요
  const [isMaker, setIsMaker] = useState(false);

  const encrypted = !!responsePubkey;

  useEffect(() => {
    // SSR 하이드레이션 불일치 방지 — effect 내 지연 setState (list-client와 동일 패턴)
    const entry = getRegistry().find(
      (e) => e.ref === invitationId && e.role === "made",
    );
    const id = setTimeout(() => setIsMaker(!!entry), 0);
    return () => clearTimeout(id);
  }, [invitationId]);

  function respond(status: "attend" | "decline" | "maybe") {
    if (!name.trim()) {
      setMessage("별명을 입력해주세요.");
      return;
    }
    setPicked(status);
    setMessage(null);
    startTransition(async () => {
      const alias = name.trim();
      let result;
      if (encrypted && responsePubkey) {
        const trimmedMsg = msg.trim();
        const ciphertext = await encryptResponse(responsePubkey, {
          a: alias,
          s: status,
          ...(trimmedMsg ? { m: trimmedMsg.slice(0, 200) } : {}),
        });
        result = await submitEncryptedResponse(
          invitationId,
          ciphertext,
          status,
          getOrCreateRespondentKey(invitationId),
          invitedVia,
        );
      } else {
        // 레거시 초대장(공개키 미등록) — 평문 응답 폴백
        result = await submitResponse(
          invitationId,
          alias,
          status,
          invitedVia,
        );
      }
      if (result.ok) {
        setMessage("응답이 기록되었습니다.");
      } else if (result.reason === "full") {
        setMessage("정원이 마감되었습니다.");
      } else if (result.reason === "locked") {
        setMessage("이 초대장은 현재 잠겨 있습니다.");
      } else {
        setMessage(result.message ?? "응답 처리에 실패했습니다.");
      }
    });
  }

  if (isMaker) return null;

  return (
    <section className="mt-4">
      <label className="mb-1 block text-sm font-medium" htmlFor="guest_name">
        {encrypted ? "별명" : "이름"}
      </label>
      <input
        id="guest_name"
        value={name}
        onChange={(e) => setName(e.target.value)}
        placeholder={encrypted ? "표시될 별명을 입력하세요" : "이름을 입력하세요"}
        maxLength={encrypted ? 30 : 50}
        className="mb-2 w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-base dark:border-neutral-700 dark:bg-neutral-900"
      />
      {encrypted && (
        <>
          <input
            value={msg}
            onChange={(e) => setMsg(e.target.value)}
            placeholder="메시지 (선택, 최대 200자)"
            maxLength={200}
            className="mb-2 w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-900"
          />
          <p className="mb-2 text-xs text-neutral-500">
            🔒 별명·참석 여부·메시지는 암호화되어 초대자에게만 공개됩니다.
          </p>
        </>
      )}
      <div className="grid grid-cols-3 gap-2">
        <button
          onClick={() => respond("attend")}
          disabled={disabled || pending}
          className={`rounded-md py-3 font-bold text-neutral-900 transition active:bg-yellow-500 disabled:opacity-40 ${
            picked === "attend" ? "bg-yellow-500 ring-2 ring-yellow-700" : "bg-yellow-400"
          }`}
        >
          참석
        </button>
        <button
          onClick={() => respond("maybe")}
          disabled={pending}
          className={`rounded-md py-3 font-bold text-white transition active:bg-orange-500 disabled:opacity-40 ${
            picked === "maybe" ? "bg-orange-500 ring-2 ring-orange-700" : "bg-orange-400"
          }`}
        >
          미정
        </button>
        <button
          onClick={() => respond("decline")}
          disabled={pending}
          className={`rounded-md py-3 font-bold text-white transition active:bg-red-500 disabled:opacity-40 ${
            picked === "decline" ? "bg-red-500 ring-2 ring-red-700" : "bg-red-400"
          }`}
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
