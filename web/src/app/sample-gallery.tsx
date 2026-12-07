"use client";

import { useState } from "react";
import Link from "next/link";

// 홈 화면 "테마별 미리보기" — 샘플 초대장 카드 가로 갤러리.
// page.tsx(서버)에서 invitation 데이터를 조회해 samples prop으로 전달.
export interface SampleCard {
  slug: string;
  category: string;
  kind: "photo" | "ai";
  title: string;
  eventAt: string;
  placeName: string | null;
  imageUrl: string | null;
}

const KIND_BADGE: Record<string, string> = {
  photo: "✍️ 직접 만든 당신만의 초대장",
  ai: "✨ AI 일러스트",
};

export function SampleGallery({ samples }: { samples: SampleCard[] }) {
  const categories = [...new Set(samples.map((s) => s.category))];
  const [active, setActive] = useState(categories[0] ?? "");
  const visible = samples.filter((s) => s.category === active);

  if (samples.length === 0) return null;

  return (
    <section className="mt-4.5">
      <p className="mb-0.5 text-sm font-bold text-neutral-700 dark:text-neutral-300">
        🙌 이런 모임도 만들 수 있어요
      </p>
      <p className="mb-2 text-[12px] font-medium text-neutral-500 dark:text-neutral-400">
        나만의 스타일로, 직접 만들기 or AI로 바로 만들기 — 예시 이미지
      </p>
      {/* 테마 칩 — 가로 스크롤 */}
      <div className="mb-3 flex gap-1.5 overflow-x-auto pb-1">
        {categories.map((c) => (
          <button
            key={c}
            type="button"
            onClick={() => setActive(c)}
            className={`block w-24 shrink-0 truncate rounded-full px-1 py-1 text-center text-xs font-bold ${
              active === c
                ? "bg-neutral-900 text-white dark:bg-neutral-100 dark:text-neutral-900"
                : "bg-white text-neutral-600 border border-neutral-200 dark:bg-neutral-800 dark:text-neutral-300 dark:border-neutral-700"
            }`}
          >
            {c}
          </button>
        ))}
      </div>

      {/* 샘플 카드 — 실사/AI 2종 (ai는 데이터 추가 시 자동 표시) */}
      <div className="flex gap-3 overflow-x-auto pb-1">
        {visible.map((s) => (
          <Link
            key={s.slug + s.kind}
            href={`/i/${encodeURIComponent(s.slug)}`}
            className="w-44 shrink-0 overflow-hidden rounded-2xl border border-neutral-200 bg-white shadow-sm transition-transform active:scale-[0.97] dark:border-neutral-700 dark:bg-neutral-900"
          >
            <div className="relative h-28 w-full bg-neutral-100 dark:bg-neutral-800">
              {s.imageUrl ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img
                  src={s.imageUrl}
                  alt={s.title}
                  className="h-full w-full object-cover"
                  loading="lazy"
                />
              ) : (
                <div className="flex h-full items-center justify-center text-2xl">🎈</div>
              )}
              <span className="absolute left-1.5 top-1.5 rounded-full bg-black/55 px-2 py-0.5 text-[10px] font-bold text-white">
                {KIND_BADGE[s.kind] ?? s.kind}
              </span>
            </div>
            <div className="p-2.5">
              <p className="truncate text-[13px] font-bold text-neutral-900 dark:text-neutral-100">
                {s.title}
              </p>
              <p className="mt-0.5 truncate text-[11px] text-neutral-500 dark:text-neutral-400">
                {new Date(s.eventAt).toLocaleDateString("ko-KR", {
                  month: "long",
                  day: "numeric",
                  weekday: "short",
                })}
                {s.placeName ? ` · ${s.placeName}` : ""}
              </p>
            </div>
          </Link>
        ))}
      </div>
      <p className="mt-2 text-[11px] leading-relaxed text-neutral-400 dark:text-neutral-500">
        ※ 샘플 이미지는 예시입니다 · 내 사진 업로드, Pixabay 검색, AI 생성 지원
      </p>
    </section>
  );
}
