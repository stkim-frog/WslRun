"use client";

import { useEffect, useSyncExternalStore } from "react";
import { type JazzTrack } from "@/lib/jazz";
import {
  getJazzState,
  jazzToggle,
  setJazzCatalog,
  subscribeJazz,
} from "@/lib/jazz-player";

const INK = "#3C1E1E";
const SUB = "#8A8A8E";

// 재즈 연주 목록 — 곡 탭 재생/일시정지, 종료 시 다음 곡 자동 재생.
// 재생은 lib/jazz-player 모듈 싱글턴 — 이 페이지를 벗어나도 계속 재생되고
// 레이아웃의 JazzMiniBar로 상태 확인/제어 가능.
export function JazzClient({
  tracks,
  loadError,
}: {
  tracks: JazzTrack[];
  loadError: boolean;
}) {
  const s = useSyncExternalStore(subscribeJazz, getJazzState, getJazzState);

  useEffect(() => {
    setJazzCatalog(tracks);
  }, [tracks]);

  if (loadError || tracks.length === 0) {
    return (
      <div className="mx-auto max-w-md px-5 py-16 text-center">
        <p className="text-sm" style={{ color: SUB }}>
          음악 목록을 불러오지 못했습니다. 잠시 후 다시 시도해주세요.
        </p>
      </div>
    );
  }

  return (
    <div className="mx-auto max-w-md px-5 pb-24 pt-4">
      <div className="mb-1 flex items-baseline gap-2">
        <h1 className="text-lg font-extrabold" style={{ color: INK }}>
          🎷 재즈 연주
        </h1>
        <span className="text-xs" style={{ color: SUB }}>
          {tracks.length}곡
        </span>
      </div>
      <p className="mb-4 text-[11px]" style={{ color: SUB }}>
        곡을 탭하면 재생됩니다. 다른 화면으로 이동해도 계속 재생됩니다.
      </p>
      <ul className="flex flex-col gap-1.5">
        {tracks.map((t, i) => {
          const playing = s.track?.id === t.id && s.playing;
          const current = s.track?.id === t.id;
          return (
            <li key={t.id}>
              <button
                type="button"
                onClick={() => void jazzToggle(t)}
                className={`flex w-full items-center gap-3 rounded-xl border px-3 py-2.5 text-left transition ${
                  playing
                    ? "border-yellow-400 bg-yellow-50"
                    : current
                      ? "border-yellow-300 bg-yellow-50/60"
                      : "border-neutral-200 bg-white hover:border-yellow-300"
                }`}
              >
                <span className="w-7 shrink-0 text-center text-xs" style={{ color: SUB }}>
                  {playing ? "🎵" : current && s.loading ? "…" : i + 1}
                </span>
                <span className="min-w-0 flex-1">
                  <span
                    className="block truncate text-[13.5px] font-bold"
                    style={{ color: INK }}
                  >
                    {t.title}
                  </span>
                  <span className="block truncate text-[11px]" style={{ color: SUB }}>
                    {t.artist} · {t.length}
                  </span>
                </span>
                <span className="shrink-0 text-lg" style={{ color: playing ? "#EAB308" : SUB }}>
                  {playing ? "⏸" : "▶"}
                </span>
              </button>
            </li>
          );
        })}
      </ul>
    </div>
  );
}
