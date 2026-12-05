"use client";

import { useState } from "react";

// AI 장소 이미지 생성 — 테마 프리셋 + 문구로 Gemini 이미지 생성,
// 결과 미리보기 후 '사용' 선택 시 hidden 필드(ai_image_url)로 폼에 전달.
// 파일 업로드가 있으면 업로드가 우선 적용됨 (createInvitation 우선순위).

const THEMES = [
  { value: "warm", label: "따뜻한 모임" },
  { value: "minimal", label: "미니멀" },
  { value: "festive", label: "화려한 축제" },
  { value: "dreamy", label: "감성적인" },
  { value: "modern", label: "모던한 모임" },
] as const;

const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-900";

export function AiImageField() {
  const [theme, setTheme] = useState<string>("warm");
  const [phrase, setPhrase] = useState("");
  const [pending, setPending] = useState(false);
  const [preview, setPreview] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function generate() {
    setPending(true);
    setError(null);
    setPreview(null);
    try {
      const form = document.getElementById("title");
      const title = form instanceof HTMLInputElement ? form.value : "";
      const res = await fetch("/api/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          theme,
          phrase: phrase.trim().slice(0, 100),
          title: title.trim().slice(0, 60),
        }),
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      if (!data.ok || !data.url) {
        setError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      setPreview(data.url);
      // 파일 선택 상태 초기화 — 이후 파일을 고르면 업로드가 우선 적용됨
      document
        .getElementById("image")
        ?.dispatchEvent(new Event("wslrun:clear-image"));
    } catch {
      setError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setPending(false);
    }
  }

  return (
    <div className="mt-2 rounded-md border border-dashed border-neutral-300 p-3 dark:border-neutral-700">
      <p className="mb-2 text-xs font-medium text-neutral-600 dark:text-neutral-400">
        ✨ AI로 장소 이미지 만들기
      </p>
      <div className="mb-2 flex gap-2">
        <select
          value={theme}
          onChange={(e) => setTheme(e.target.value)}
          className={input}
          aria-label="이미지 테마"
        >
          {THEMES.map((t) => (
            <option key={t.value} value={t.value}>
              {t.label}
            </option>
          ))}
        </select>
        <input
          value={phrase}
          onChange={(e) => setPhrase(e.target.value)}
          placeholder="분위기/장면 (선택)"
          maxLength={100}
          className={`${input} flex-1`}
        />
      </div>
      <button
        type="button"
        onClick={generate}
        disabled={pending}
        className="w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-sm font-medium text-neutral-700 disabled:opacity-50 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-200"
      >
        {pending ? "생성 중... (10~30초)" : "AI 이미지 생성"}
      </button>
      {error && <p className="mt-2 text-xs text-red-600">{error}</p>}
      {preview && (
        <div className="mt-3">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={preview}
            alt="AI 생성 미리보기"
            className="w-full rounded-md object-cover"
          />
          <input type="hidden" name="ai_image_url" value={preview} />
          <div className="mt-1 flex items-center justify-between">
            <p className="text-xs text-neutral-500">
              파일을 선택하면 업로드한 사진이 우선 적용됩니다.
            </p>
            <button
              type="button"
              onClick={() => {
                setPreview(null);
                document
                  .getElementById("image")
                  ?.dispatchEvent(new Event("wslrun:clear-image"));
              }}
              className="text-xs text-neutral-500 underline"
            >
              사용 안 함
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
