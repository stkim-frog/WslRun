"use client";

import { useRef, useState } from "react";

// 카테고리 칩 그리드 — 3개 세로 컬럼(i % 3 분배) 가로 스크롤.
// 앱 CategoryChipGrid와 동일 배치. 칩 탭 시 화면 중앙에 확대 미리보기를
// 잠시 표시했다가 자동으로 사라진다 (category-peek 키프레임, globals.css).
export function CategoryChipGrid({
  categories,
  selected,
  onSelect,
}: {
  categories: string[];
  selected: string;
  onSelect: (c: string) => void;
}) {
  const [peek, setPeek] = useState<string | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);

  function pick(c: string) {
    onSelect(c);
    setPeek(c);
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => setPeek(null), 800);
  }

  return (
    <>
      <div
        className="flex gap-2 overflow-x-auto"
        style={{ scrollbarWidth: "thin" }}
      >
        {[0, 1, 2].map((row) => (
          <div key={row} className="flex shrink-0 flex-col gap-2">
            {categories
              .filter((_, i) => i % 3 === row)
              .map((c) => (
                <button
                  key={c}
                  type="button"
                  onClick={() => pick(c)}
                  className={`block w-24 shrink-0 truncate rounded-full px-1 py-1 text-center text-xs font-bold ${
                    selected === c
                      ? "bg-yellow-400 text-neutral-900"
                      : "bg-neutral-100 text-neutral-600 dark:bg-neutral-800 dark:text-neutral-300"
                  }`}
                >
                  {c}
                </button>
              ))}
          </div>
        ))}
      </div>
      {peek && (
        <div className="pointer-events-none fixed inset-0 z-[100] flex items-center justify-center">
          <div className="absolute inset-0 bg-black/25" />
          <div className="category-peek relative rounded-full bg-yellow-400 px-7 py-3 text-lg font-bold text-neutral-900 shadow-xl ring-2 ring-yellow-600">
            {peek}
          </div>
        </div>
      )}
    </>
  );
}
