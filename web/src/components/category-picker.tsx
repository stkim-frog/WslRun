"use client";

import { useState } from "react";
import { CategoryChipGrid } from "./category-chip-grid";

// 카테고리 피커 — 선택된 카테고리 1개만 표시하는 버튼 + 탭하면
// 전체 카테고리 그리드를 모달로 보여준다. 상시 공간을 ~100px → ~50px로 절약.
// 모달 안에서는 CategoryChipGrid(3컬럼 가로 스크롤 + 확대 미리보기)를 그대로 사용.
export function CategoryPicker({
  categories,
  selected,
  onSelect,
}: {
  categories: string[];
  selected: string;
  onSelect: (c: string) => void;
}) {
  const [open, setOpen] = useState(false);

  return (
    <>
      <button
        type="button"
        onClick={() => setOpen(true)}
        className="flex w-full items-center justify-between gap-2 rounded-xl border border-neutral-200 bg-white px-4 py-3 text-sm font-bold text-neutral-800 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-100"
      >
        <span className="truncate">{selected}</span>
        <span className="shrink-0 text-xs font-medium text-neutral-400">
          변경
        </span>
      </button>
      {open && (
        <div
          className="fixed inset-0 z-50 flex items-end justify-center sm:items-center"
          onClick={() => setOpen(false)}
        >
          <div className="absolute inset-0 bg-black/40" />
          <div
            className="relative w-full max-w-md rounded-t-2xl bg-white p-4 pb-6 dark:bg-neutral-900 sm:rounded-2xl"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="mb-3 flex items-center justify-between">
              <p className="text-sm font-bold text-neutral-800 dark:text-neutral-100">
                어떤 모임인가요?
              </p>
              <button
                type="button"
                onClick={() => setOpen(false)}
                className="text-xs font-medium text-neutral-400 hover:text-neutral-600"
              >
                닫기
              </button>
            </div>
            <CategoryChipGrid
              categories={categories}
              selected={selected}
              onSelect={(c) => {
                onSelect(c);
                // 확대 미리보기가 잠깐 보이도록 닫기는 살짝 지연
                setTimeout(() => setOpen(false), 500);
              }}
            />
          </div>
        </div>
      )}
    </>
  );
}
