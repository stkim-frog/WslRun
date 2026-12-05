"use client";

import { useRef, useState } from "react";

const IMAGES = [
  "/samples/sample_1.webp",
  "/samples/sample_2.webp",
  "/samples/sample_3.webp",
  "/samples/sample_4.webp",
  "/samples/sample_5.webp",
  "/samples/sample_6.webp",
  "/samples/sample_7.webp",
];

// 샘플 초대장 캐러셀 — 앱 홈 탭과 동일 이미지, 가로 스크롤 스냅
export function SampleCarousel() {
  const trackRef = useRef<HTMLDivElement>(null);
  const [page, setPage] = useState(0);

  function onScroll() {
    const el = trackRef.current;
    if (!el) return;
    const i = Math.round(el.scrollLeft / el.clientWidth);
    setPage(Math.min(Math.max(i, 0), IMAGES.length - 1));
  }

  function go(i: number) {
    const el = trackRef.current;
    if (!el) return;
    el.scrollTo({ left: el.clientWidth * i, behavior: "smooth" });
  }

  return (
    <div>
      <div
        ref={trackRef}
        onScroll={onScroll}
        className="flex snap-x snap-mandatory overflow-x-auto pb-1 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
      >
        {IMAGES.map((src) => (
          <div key={src} className="w-full shrink-0 snap-center px-2">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={src}
              alt="샘플 초대장"
              className="aspect-[3/2] w-full rounded-2xl object-cover"
            />
          </div>
        ))}
      </div>
      <div className="mt-3 flex justify-center gap-1.5">
        {IMAGES.map((_, i) => (
          <button
            key={i}
            onClick={() => go(i)}
            aria-label={`샘플 ${i + 1}`}
            className={`h-2 rounded-full transition-all ${
              page === i ? "w-5 bg-neutral-900 dark:bg-neutral-100" : "w-2 bg-neutral-300 dark:bg-neutral-600"
            }`}
          />
        ))}
      </div>
    </div>
  );
}
