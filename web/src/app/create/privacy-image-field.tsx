"use client";

import { forwardRef, useState } from "react";
import { ImageField, type ImageFieldHandle } from "../image-field";

// 장소 사진 공개 범위 선택 — Private(기본, E2EE+픽셀화 미리보기) / Public(공개 업로드)
// "안전한 기본값" 원칙: 명시적으로 Public을 선택한 경우에만 공개 경로 사용 (REQ-035)
export const PrivacyImageField = forwardRef<ImageFieldHandle, {
  className?: string;
  onModeChange?: (mode: "private" | "public") => void;
  onFileChange?: (name: string | null) => void;
  onPreviewUrlChange?: (url: string | null) => void;
}>(function PrivacyImageField({
  className,
  onModeChange,
  onFileChange,
  onPreviewUrlChange,
}, ref) {
  const [mode, setMode] = useState<"private" | "public">("private");
  const [showInfo, setShowInfo] = useState(false);

  function select(next: "private" | "public") {
    setMode(next);
    onModeChange?.(next);
  }

  return (
    <div>
      {/* 사진 첨부 영역 — 비공개/공개는 이 업로드 사진에만 적용 */}
      <ImageField
        ref={ref}
        className={className}
        mode={mode}
        onFileChange={onFileChange}
        onPreviewUrlChange={onPreviewUrlChange}
      />

      <div className="mt-3 mb-2 flex items-center gap-2">
        <div className="grid flex-1 grid-cols-2 gap-2">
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
        <button
          type="button"
          onClick={() => setShowInfo((v) => !v)}
          aria-label="공개 범위 설명"
          className="rounded-md border border-neutral-300 px-2.5 py-2 text-neutral-500 hover:bg-neutral-50 dark:border-neutral-600 dark:text-neutral-400 dark:hover:bg-neutral-800"
        >
          {showInfo ? "✕" : "ⓘ"}
        </button>
      </div>

      {/* 설명 말풍선 — 두 처리 방식의 차이를 상세히 안내 */}
      {showInfo && (
        <div className="relative mb-2 rounded-lg border border-neutral-200 bg-white p-3 text-xs leading-relaxed text-neutral-600 shadow-sm dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300">
          <span className="absolute -top-1.5 right-6 h-3 w-3 rotate-45 border-l border-t border-neutral-200 bg-white dark:border-neutral-700 dark:bg-neutral-900" />
          <p className="font-bold text-neutral-800 dark:text-neutral-100">
            🔒 비공개 (기본)
          </p>
          <p className="mt-1">
            직접 올린 사진이 기기에서 암호화되어 전송·저장됩니다. 초대장 링크를 아는
            참석자만 복호화해서 볼 수 있고, 카카오톡 링크 미리보기에는
            픽셀화+워터마크 또는 워터마크 중 선택한 별도 이미지가
            노출됩니다. 서버와 관리자도 원본을 볼 수 없습니다.
          </p>
          <p className="mt-1">
            카카오톡으로 공유할 때 보낼 사진을 선택할 수 있습니다.
          </p>
          <p className="mt-1">
            1. 픽셀화+워터마크 — 안전하지만 흐릿합니다
            <br />
            2. 워터마크 — 선명하지만 사진 원본에 가깝습니다
          </p>
          <p className="mt-2 font-bold text-neutral-800 dark:text-neutral-100">
            🌐 공개
          </p>
          <p className="mt-1">
            직접 올린 사진이 워터마크가 적용된 공개 이미지로 업로드됩니다.
            링크를 모르는 사람도 이미지 주소를 알면 볼 수 있고, 카카오톡
            미리보기에도 실제 사진이 노출될 수 있습니다. 얼굴이나 계좌번호 등
            민감한 정보가 담긴 사진은 비공개를 권장합니다.
          </p>
        </div>
      )}

      <p className="text-xs text-neutral-500">
        {mode === "private"
          ? "직접 올린 사진이 암호화되어 초대장 안에서만 보입니다. 카톡 미리보기는 워터마크 이미지입니다."
          : "직접 올린 사진이 공개 이미지로 업로드됩니다. 누구나 볼 수 있습니다."}
      </p>
    </div>
  );
});
