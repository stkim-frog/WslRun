"use client";

import { useEffect, useState } from "react";
import { decryptBytes, resolveImageKey } from "@/lib/e2ee";

// 장소 사진 표시 — E2EE 암호문이 있으면 키(#k= fragment 또는 localStorage)로
// 복호화해 원본(워터마크 포함)을 보여주고, 키가 없으면 공개 미리보기를 표시.
export function PlacePhoto({
  encUrl,
  previewUrl,
  storageKey,
  alt,
  className,
}: {
  encUrl: string | null;
  previewUrl: string | null;
  storageKey: string;
  alt: string;
  className?: string;
}) {
  // 복호화 결과는 encUrl에 귀속 — 이미지 교체/공개 폴백 전환 시 자동으로 미리보기로 돌아감
  const [decrypted, setDecrypted] = useState<{ encUrl: string; url: string } | null>(
    null,
  );

  useEffect(() => {
    if (!encUrl) return;
    let objectUrl: string | null = null;
    let cancelled = false;

    (async () => {
      const keyB64 = resolveImageKey(storageKey);
      if (!keyB64) return; // 키 없음 → previewUrl 그대로 표시
      try {
        const res = await fetch(encUrl);
        if (!res.ok) throw new Error(`fetch ${res.status}`);
        const enc = new Uint8Array(await res.arrayBuffer());
        const plain = await decryptBytes(enc, keyB64);
        const blob = new Blob([plain.buffer as ArrayBuffer], {
          type: "image/jpeg",
        });
        objectUrl = URL.createObjectURL(blob);
        if (cancelled) {
          URL.revokeObjectURL(objectUrl);
          objectUrl = null;
          return;
        }
        setDecrypted({ encUrl, url: objectUrl });
      } catch {
        // 복호화 실패 — 미리보기로 폴백 (decrypted가 null이므로 자동)
      }
    })();

    return () => {
      cancelled = true;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [encUrl, storageKey]);

  // 복호화 성공 시 원본, 그 외(키 없음/실패/암호문 없음/이미지 교체) 미리보기
  const showUrl =
    decrypted && decrypted.encUrl === encUrl ? decrypted.url : previewUrl;
  if (!showUrl) return null;
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img
      src={showUrl}
      alt={alt}
      className={className}
      onError={() => {
        if (decrypted) setDecrypted(null);
      }}
    />
  );
}
