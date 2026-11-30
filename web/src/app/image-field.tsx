"use client";

import { useRef, useState } from "react";

const MAX_DIM = 1600;
const MAX_OUTPUT_BYTES = 3 * 1024 * 1024; // Vercel 4.5MB 본문 제한 여유분
const INPUT_BYTES = 15 * 1024 * 1024;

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
    if (file.size > INPUT_BYTES) {
      setNotice("이미지 파일은 15MB 이하여야 합니다.");
      input.value = "";
      return;
    }

    try {
      const resized = await resize(file);
      const dt = new DataTransfer();
      dt.items.add(resized);
      input.files = dt.files;
      const before = Math.round(file.size / 1024);
      const after = Math.round(resized.size / 1024);
      setNotice(
        resized.size < file.size
          ? `업로드 용량: ${before}KB → ${after}KB (자동 압축됨)`
          : `업로드 용량: ${after}KB`,
      );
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

  const base = file.name.replace(/\.[^.]+$/, "") || "place";
  // 품질/해상도를 단계적으로 낮춰 출력이 ~3MB 이하가 되도록 함
  const steps: Array<[number, number]> = [
    [MAX_DIM, 0.85],
    [MAX_DIM, 0.7],
    [1200, 0.7],
    [1000, 0.6],
  ];

  let last: File | null = null;
  for (const [dim, quality] of steps) {
    const blob = await drawJpeg(bitmap, dim, quality);
    if (!blob) continue;
    last = new File([blob], `${base}.jpg`, { type: "image/jpeg" });
    if (last.size <= MAX_OUTPUT_BYTES) break;
  }
  bitmap.close();
  if (!last) throw new Error("toBlob failed");
  return last;
}

function drawJpeg(
  bitmap: ImageBitmap,
  maxDim: number,
  quality: number,
): Promise<Blob | null> {
  const scale = Math.min(1, maxDim / Math.max(bitmap.width, bitmap.height));
  const w = Math.max(1, Math.round(bitmap.width * scale));
  const h = Math.max(1, Math.round(bitmap.height * scale));

  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) return Promise.resolve(null);
  ctx.drawImage(bitmap, 0, 0, w, h);

  return new Promise((resolve) =>
    canvas.toBlob(resolve, "image/jpeg", quality),
  );
}
