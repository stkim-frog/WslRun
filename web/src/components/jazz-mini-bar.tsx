"use client";

import { useSyncExternalStore } from "react";
import Link from "next/link";
import {
  getJazzState,
  jazzStop,
  jazzToggle,
  subscribeJazz,
} from "@/lib/jazz-player";

const INK = "#3C1E1E";
const SUB = "#8A8A8E";

// 재즈 재생 중 미니 바 — /jazz를 벗어나도 재생 상태 확인/제어.
// 모바일 하단 탭 위, 데스크톱 우하단에 고정 표시.
export function JazzMiniBar() {
  const s = useSyncExternalStore(subscribeJazz, getJazzState, getJazzState);
  if (!s.track) return null;

  return (
    <div className="pointer-events-none fixed inset-x-0 bottom-[calc(3.6rem+env(safe-area-inset-bottom))] z-20 flex justify-center px-4 md:bottom-4">
      <div className="pointer-events-auto flex w-full max-w-md items-center gap-3 rounded-2xl border border-yellow-300 bg-white/95 px-4 py-2.5 shadow-lg backdrop-blur dark:border-yellow-500/40 dark:bg-neutral-900/95">
        <Link href="/jazz" className="flex min-w-0 flex-1 items-center gap-3">
          <span className="text-lg" aria-hidden>
            {s.playing ? "🎵" : "🎷"}
          </span>
          <span className="min-w-0">
            <span
              className="block truncate text-[13px] font-bold"
              style={{ color: INK }}
            >
              {s.track.title}
            </span>
            <span className="block truncate text-[11px]" style={{ color: SUB }}>
              {s.track.artist} · {s.playing ? "재생 중" : "일시정지"}
            </span>
          </span>
        </Link>
        <button
          type="button"
          onClick={() => void jazzToggle(s.track!)}
          className="shrink-0 rounded-full px-2 py-1 text-lg"
          aria-label={s.playing ? "일시정지" : "재생"}
        >
          {s.loading ? "…" : s.playing ? "⏸" : "▶"}
        </button>
        <button
          type="button"
          onClick={jazzStop}
          className="shrink-0 rounded-full px-1 py-1 text-sm"
          aria-label="닫기"
          title="미니 플레이어 닫기"
        >
          ✕
        </button>
      </div>
    </div>
  );
}
