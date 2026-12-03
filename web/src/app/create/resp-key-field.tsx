"use client";

import { useEffect, useState } from "react";
import {
  RESPKEY_PENDING,
  generateResponseKeyPair,
} from "@/lib/resp-crypto";

// 응답 E2EE 키쌍 생성 — 클라이언트에서만 수행(private key는 서버에 안 감).
// public key는 hidden input으로 폼 제출, private key(JWK)는 pending으로
// localStorage에 보관 → 생성 후 상세 페이지(관리자 컨텍스트)에서 이관.
export function RespKeyField() {
  const [ready, setReady] = useState(false);
  const [pubkey, setPubkey] = useState("");

  useEffect(() => {
    let cancelled = false;
    generateResponseKeyPair()
      .then(({ privateJwk, publicB64 }) => {
        if (cancelled) return;
        window.localStorage.setItem(RESPKEY_PENDING, JSON.stringify(privateJwk));
        setPubkey(publicB64);
        setReady(true);
      })
      .catch(() => {
        // 키 생성 실패 시 필드 없이 제출 — 서버가 response_pubkey 없는 초대장 생성
        setReady(true);
      });
    return () => {
      cancelled = true;
    };
  }, []);

  if (!ready) return null;
  return <input type="hidden" name="response_pubkey" value={pubkey} />;
}
