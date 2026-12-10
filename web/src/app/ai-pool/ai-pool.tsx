"use client";

import { useEffect, useMemo, useState } from "react";
import {
  AI_CATEGORIES,
  AI_IMAGE_STYLES,
  AI_STYLES,
  aiCategoryKey,
  orderedCategories,
} from "@/lib/ai-styles";
import { useCurrentMonth } from "@/lib/use-current-month";

// AI 이미지 풀 — /api/ai-image-pool 인덱스를 카테고리/화풍/이미지 매체별로
// 필터링해 카드 그리드로 보여준다.

type PoolImage = {
  url: string;
  category: string;
  theme: string;
  imageStyle: string;
  quality: string;
  phrase: string;
  uses: number;
  created: number;
};

const STYLE_LABEL: Record<string, string> = {
  illustration: "🎨 일러스트",
  photo: "📷 실사",
};

const QUALITY_LABEL: Record<string, string> = {
  paid: "💎 유료",
  pixabay: "📷 Pixabay",
};

const THEME_LABEL = new Map(AI_STYLES.map((s) => [s.value, s.label]));
const CATEGORY_LABEL = new Map(
  AI_CATEGORIES.map((c) => [aiCategoryKey(c), c]),
);

function chipClass(active: boolean) {
  return `shrink-0 whitespace-nowrap rounded-full border px-3 py-1.5 text-xs ${
    active
      ? "border-yellow-500 bg-yellow-50 font-bold text-neutral-900 dark:bg-yellow-950/40 dark:text-neutral-100"
      : "border-neutral-200 bg-white text-neutral-600 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
  }`;
}

export function AiPool() {
  const month = useCurrentMonth();
  const [images, setImages] = useState<PoolImage[]>([]);
  const [loading, setLoading] = useState(true);
  const [category, setCategory] = useState("all");
  const [imageStyle, setImageStyle] = useState("all");
  const [theme, setTheme] = useState("all");
  const [source, setSource] = useState("all");

  useEffect(() => {
    let cancelled = false;
    fetch("/api/ai-image-pool")
      .then((r) => r.json())
      .then((d) => {
        if (cancelled) return;
        if (d?.ok === true && Array.isArray(d.images)) {
          setImages(d.images as PoolImage[]);
        }
      })
      .catch(() => {})
      .finally(() => {
        if (!cancelled) setLoading(false);
      });
    return () => {
      cancelled = true;
    };
  }, []);

  // 필터에 등장하는 화풍만 노출 (실제 풀에 있는 테마)
  const themes = useMemo(() => {
    const set = new Set(images.map((i) => i.theme).filter(Boolean));
    return AI_STYLES.filter((s) => set.has(s.value));
  }, [images]);

  const filtered = useMemo(
    () =>
      images.filter(
        (i) =>
          (source === "all" ||
            (source === "pixabay") === (i.quality === "pixabay")) &&
          (category === "all" || i.category === category) &&
          (imageStyle === "all" || i.imageStyle === imageStyle) &&
          (theme === "all" || i.theme === theme),
      ),
    [images, source, category, imageStyle, theme],
  );

  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col bg-[#F7F7F9] px-5 pt-4 pb-8">
      <header className="pt-3">
        <h1 className="text-xl font-extrabold text-neutral-900 dark:text-neutral-100">
          🖼️ AI 이미지 풀
        </h1>
        <p className="mt-1 text-xs text-neutral-500 dark:text-neutral-400">
          카테고리·화풍·이미지 스타일별로 AI 생성 + Pixabay 추천 사진을 모아봤어요
          {images.length > 0 && ` · 총 ${images.length}장`}
        </p>
      </header>

      {/* 출처 필터 */}
      <div className="mt-4 flex gap-1.5">
        {[
          ["all", "전체"],
          ["ai", "✨ AI 생성"],
          ["pixabay", "📷 Pixabay"],
        ].map(([v, label]) => (
          <button
            key={v}
            type="button"
            onClick={() => setSource(v)}
            className={chipClass(source === v)}
          >
            {label}
          </button>
        ))}
      </div>

      {/* 카테고리 필터 */}
      <div className="mt-2 flex gap-1.5 overflow-x-auto pb-1">
        <button
          type="button"
          onClick={() => setCategory("all")}
          className={chipClass(category === "all")}
        >
          전체모임
        </button>
        {orderedCategories(month).map((c) => {
          const key = aiCategoryKey(c);
          return (
            <button
              key={c}
              type="button"
              onClick={() => setCategory(category === key ? "all" : key)}
              className={chipClass(category === key)}
            >
              {c}
            </button>
          );
        })}
      </div>

      {/* 이미지 매체 필터 */}
      <div className="mt-2 flex gap-1.5">
        <button
          type="button"
          onClick={() => setImageStyle("all")}
          className={chipClass(imageStyle === "all")}
        >
          전체 스타일
        </button>
        {AI_IMAGE_STYLES.map((s) => (
          <button
            key={s.value}
            type="button"
            onClick={() =>
              setImageStyle(imageStyle === s.value ? "all" : s.value)
            }
            className={chipClass(imageStyle === s.value)}
          >
            {s.label}
          </button>
        ))}
      </div>

      {/* 화풍 필터 — 풀에 실제 존재하는 테마만 */}
      {themes.length > 1 && (
        <div className="mt-2 flex gap-1.5 overflow-x-auto pb-1">
          <button
            type="button"
            onClick={() => setTheme("all")}
            className={chipClass(theme === "all")}
          >
            전체 화풍
          </button>
          {themes.map((s) => (
            <button
              key={s.value}
              type="button"
              onClick={() => setTheme(theme === s.value ? "all" : s.value)}
              className={chipClass(theme === s.value)}
            >
              {s.label}
            </button>
          ))}
        </div>
      )}

      {/* 카드 그리드 */}
      {loading ? (
        <div className="mt-10 flex justify-center">
          <div className="h-8 w-8 animate-spin rounded-full border-2 border-neutral-300 border-t-yellow-500" />
        </div>
      ) : filtered.length === 0 ? (
        <p className="mt-10 text-center text-sm text-neutral-400">
          {images.length === 0
            ? "아직 모인 AI 이미지가 없어요. AI 감성 초대장에서 이미지를 생성해보세요!"
            : "조건에 맞는 이미지가 없어요."}
        </p>
      ) : (
        <div className="mt-4 grid grid-cols-2 gap-2.5">
          {filtered.map((img) => (
            <a
              key={img.url}
              href={img.url}
              target="_blank"
              rel="noreferrer"
              className="group overflow-hidden rounded-xl border border-neutral-200 bg-white shadow-sm dark:border-neutral-800 dark:bg-neutral-900"
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={img.url}
                alt={`${CATEGORY_LABEL.get(img.category) ?? img.category} ${THEME_LABEL.get(img.theme) ?? img.theme}`}
                loading="lazy"
                className="aspect-[3/4] w-full object-cover"
              />
              <div className="flex items-center gap-1 px-2 py-1.5">
                <span className="truncate text-[11px] font-bold text-neutral-800 dark:text-neutral-200">
                  {CATEGORY_LABEL.get(img.category) ?? img.category}
                </span>
                <span className="ml-auto flex shrink-0 items-center gap-1">
                  {QUALITY_LABEL[img.quality] && (
                    <span className="rounded bg-blue-50 px-1 py-0.5 text-[9px] font-bold text-blue-600 dark:bg-blue-950/40 dark:text-blue-300">
                      {QUALITY_LABEL[img.quality]}
                    </span>
                  )}
                  <span className="rounded bg-neutral-100 px-1 py-0.5 text-[9px] font-bold text-neutral-500 dark:bg-neutral-800 dark:text-neutral-400">
                    {STYLE_LABEL[img.imageStyle] ?? img.imageStyle}
                  </span>
                </span>
              </div>
              <div className="truncate px-2 pb-1.5 text-[10px] text-neutral-400">
                {img.theme
                  ? (THEME_LABEL.get(img.theme) ?? img.theme)
                  : img.phrase || "Pixabay 사진"}
                {img.uses > 1 ? ` · ${img.uses}회 사용` : ""}
              </div>
            </a>
          ))}
        </div>
      )}
    </main>
  );
}
