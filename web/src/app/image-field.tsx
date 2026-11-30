"use client";

import { useRef, useState } from "react";

const MAX_DIM = 1600;
const JPEG_QUALITY = 0.85;
const MAX_INPUT_BYTES = 15 * 1024 * 1024;

// 선택한 이미지를 canvas로 리사이즈해 input.files를 교체 —
// server action 1MB body 제한과 대용량 업로드를 방지
export function ImageField({ className }: { className?: string }) {
  const inputRef = useRef<HTMLInputElement>(null);
  const [notice, setNotice] = useState<string | null>(null);

  async function handleChange(e: React.ChangeEvent<HTMLInputElement>) {
    const input = e.target;
    const file = input.files?.[0];
    setNotice(null);
    if (!file) return;

    if (!file.type.startsWith("image/")) {
      setNotice("이미지 파일만 첨부할 수 있습니다.");
      input.value = "";
      return;
    }
    if (file.size > MAX_INPUT_BYTES) {
      setNotice("이미지 파일은 15MB 이하여야 합니다.");
      input.value = "";
      return;
    }

    try {
      const resized = await resize(file);
      const dt = new DataTransfer();
      dt.items.add(resized);
      input.files = dt.files;
      const kb = Math.round(resized.size / 1024);
      setNotice(`업로드 용량: ${kb}KB (자동 압축됨)`);
    } catch {
      // 리사이즈 실패 시 원본 유지 — 서버에서 처리 시도
      setNotice("이미지 자동 압축에 실패해 원본으로 업로드됩니다.");
    }
  }

  return (
    <div>
      <input
        ref={inputRef}
        id="image"
        name="image"
        type="file"
        accept="image/*"
        onChange={handleChange}
        className={className}
      />
      {notice && (
        <p className="mt-1 text-xs text-neutral-500">{notice}</p>
      )}
    </div>
  );
}

async function resize(file: File): Promise<File> {
  const bitmap = await createImageBitmap(file, {
    imageOrientation: "from-image",
  });
  const scale = Math.min(1, MAX_DIM / Math.max(bitmap.width, bitmap.height));
  const w = Math.max(1, Math.round(bitmap.width * scale));
  const h = Math.max(1, Math.round(bitmap.height * scale));

  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas 2d context unavailable");
  ctx.drawImage(bitmap, 0, 0, w, h);
  bitmap.close();

  const blob = await new Promise<Blob | null>((resolve) =>
    canvas.toBlob(resolve, "image/jpeg", JPEG_QUALITY),
  );
  if (!blob) throw new Error("toBlob failed");

  const base = file.name.replace(/\.[^.]+$/, "") || "place";
  return new File([blob], `${base}.jpg`, { type: "image/jpeg" });
}
