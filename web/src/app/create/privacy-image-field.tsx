"use client";

import { useState } from "react";
import { ImageField } from "../image-field";

// 장소 사진 공개 범위 선택 — Private(기본, E2EE+픽셀화 미리보기) / Public(공개 업로드)
// "안전한 기본값" 원칙: 명시적으로 Public을 선택한 경우에만 공개 경로 사용 (REQ-035)
export function PrivacyImageField({
  className,
  onModeChange,
  onFileChange,
}: {
  className?: string;
  onModeChange?: (mode: "private" | "public") => void;
  onFileChange?: (name: string | null) => void;
}) {
  const [mode, setMode] = useState<"private" | "public">("private");

  function select(next: "private" | "public") {
    setMode(next);
    onModeChange?.(next);
  }

  return (
    <div>
      <div className="mb-2 grid grid-cols-2 gap-2">
        <button
          type="button"
          onClick={() => select("private")}
          className={`rounded-md border px-3 py-2 text-sm font-bold ${
            mode === "private"
              ? "border-neutral-900 bg-neutral-900 text-white dark:border-neutral-100 dark:bg-neutral-100 dark:text-neutral-900"
              : "border-neutral-300 text-neutral-600 dark:border-neutral-600 dark:text-neutral-300"
          }`}
        >
          🔒 비공개 (기본)
        </button>
        <button
          type="button"
          onClick={() => select("public")}
          className={`rounded-md border px-3 py-2 text-sm font-bold ${
            mode === "public"
              ? "border-neutral-900 bg-neutral-900 text-white dark:border-neutral-100 dark:bg-neutral-100 dark:text-neutral-900"
              : "border-neutral-300 text-neutral-600 dark:border-neutral-600 dark:text-neutral-300"
          }`}
        >
          공개
        </button>
      </div>
      <p className="mb-2 text-xs text-neutral-500">
        {mode === "private"
          ? "사진이 암호화되어 초대장 안에서만 보입니다. 카톡 미리보기는 픽셀화+워터마크 이미지입니다."
          : "사진이 공개 이미지로 업로드됩니다. 누구나 볼 수 있습니다."}
      </p>
      <ImageField
        className={className}
        mode={mode}
        onFileChange={onFileChange}
      />
    </div>
  );
}
