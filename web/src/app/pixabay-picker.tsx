"use client";

import { useState } from "react";

type Photo = { id: number; thumb: string; full: string };

// Pixabay 실사 사진 검색 모달 — 키워드 검색 → 썸네일 그리드 → 선택 시 full URL 반환
export function PixabayPicker({
  open,
  onSelect,
  onClose,
}: {
  open: boolean;
  onSelect: (fullUrl: string, name: string) => void;
  onClose: () => void;
}) {
  const [query, setQuery] = useState("");
  const [photos, setPhotos] = useState<Photo[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [searched, setSearched] = useState(false);

  if (!open) return null;

  async function search(p: number, q = query) {
    const kw = q.trim();
    if (!kw) return;
    setLoading(true);
    setError(null);
    try {
      const res = await fetch(
        `/api/pixabay-search?q=${encodeURIComponent(kw)}&per_page=24&page=${p}`,
      );
      const data = await res.json();
      if (!res.ok || !data.ok) {
        setError(data.error ?? "검색에 실패했습니다");
        setPhotos([]);
        return;
      }
      setPhotos((prev) => (p === 1 ? data.photos : [...prev, ...data.photos]));
      setTotal(data.total ?? 0);
      setPage(p);
      setSearched(true);
    } catch {
      setError("검색에 실패했습니다. 네트워크를 확인해주세요.");
    } finally {
      setLoading(false);
    }
  }

  function pick(p: Photo) {
    onSelect(p.full, `pixabay-${p.id}.jpg`);
    onClose();
  }

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 sm:items-center sm:p-4"
      onClick={onClose}
    >
      <div
        className="flex max-h-[85vh] w-full max-w-lg flex-col rounded-t-2xl bg-white shadow-xl dark:bg-neutral-900 sm:rounded-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center gap-2 border-b border-neutral-200 p-3 dark:border-neutral-800">
          <input
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={(e) => e.key === "Enter" && search(1)}
            placeholder="검색어 입력 (예: 카페, 공원, 맛집)"
            className="flex-1 rounded-md border border-neutral-300 px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-800"
            autoFocus
          />
          <button
            type="button"
            onClick={() => search(1)}
            disabled={loading || !query.trim()}
            className="rounded-md bg-yellow-400 px-3 py-2 text-sm font-bold text-neutral-900 disabled:opacity-50"
          >
            {loading ? "검색 중…" : "검색"}
          </button>
          <button
            type="button"
            onClick={onClose}
            className="px-2 py-2 text-neutral-400"
            aria-label="닫기"
          >
            ✕
          </button>
        </div>

        <div className="flex-1 overflow-y-auto p-3">
          {error && <p className="text-xs text-red-600">{error}</p>}
          {!searched && !loading && (
            <p className="py-10 text-center text-xs text-neutral-400">
              장소나 분위기 키워드로 실사 사진을 검색하세요.
              <br />
              (예: 카페, 캠핑, 맛집, 공원)
            </p>
          )}
          {loading && photos.length === 0 && (
            <p className="py-10 text-center text-xs text-neutral-400">
              사진을 찾는 중…
            </p>
          )}
          {photos.length > 0 && (
            <>
              <div className="grid grid-cols-3 gap-2">
                {photos.map((p) => (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => pick(p)}
                    className="group relative aspect-square overflow-hidden rounded-md"
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={p.thumb}
                      alt=""
                      loading="lazy"
                      className="h-full w-full object-cover transition group-hover:scale-105"
                    />
                    <span className="absolute inset-x-0 bottom-0 bg-black/50 py-0.5 text-center text-[10px] text-white opacity-0 transition group-hover:opacity-100">
                      선택
                    </span>
                  </button>
                ))}
              </div>
              {photos.length < total && (
                <button
                  type="button"
                  onClick={() => search(page + 1)}
                  disabled={loading}
                  className="mt-3 w-full rounded-md border border-neutral-300 py-2 text-xs font-bold text-neutral-600 disabled:opacity-50 dark:border-neutral-700 dark:text-neutral-300"
                >
                  {loading ? "불러오는 중…" : `더 보기 (${photos.length}/${total})`}
                </button>
              )}
            </>
          )}
        </div>
      </div>
    </div>
  );
}
