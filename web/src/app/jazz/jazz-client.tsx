"use client";

import { useEffect, useRef, useState } from "react";
import { jazzUrl, type JazzTrack } from "@/lib/jazz";

const INK = "#3C1E1E";
const SUB = "#8A8A8E";

// 재즈 연주 목록 — 곡 탭 재생/일시정지, 종료 시 다음 곡 자동 재생
export function JazzClient({
  tracks,
  loadError,
}: {
  tracks: JazzTrack[];
  loadError: boolean;
}) {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const [playingId, setPlayingId] = useState<string | null>(null);

  useEffect(() => {
    const audio = new Audio();
    audio.preload = "none";
    audioRef.current = audio;
    const onEnd = () => {
      const idx = tracks.findIndex((t) => t.id === playingIdRef.current);
      const next = tracks[idx + 1];
      if (next) void play(next);
      else setPlayingId(null);
    };
    audio.addEventListener("ended", onEnd);
    return () => {
      audio.pause();
      audio.removeEventListener("ended", onEnd);
      audioRef.current = null;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const playingIdRef = useRef<string | null>(null);
  playingIdRef.current = playingId;

  async function play(t: JazzTrack) {
    const audio = audioRef.current;
    if (!audio) return;
    if (playingId === t.id) {
      audio.pause();
      setPlayingId(null);
      return;
    }
    audio.src = jazzUrl(t.id);
    try {
      await audio.play();
      setPlayingId(t.id);
    } catch {
      setPlayingId(null);
    }
  }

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
    <div className="mx-auto max-w-md px-5 pb-16 pt-4">
      <div className="mb-1 flex items-baseline gap-2">
        <h1 className="text-lg font-extrabold" style={{ color: INK }}>
          🎷 재즈 연주
        </h1>
        <span className="text-xs" style={{ color: SUB }}>
          {tracks.length}곡
        </span>
      </div>
      <p className="mb-4 text-[11px]" style={{ color: SUB }}>
        곡을 탭하면 재생됩니다. 다음 곡은 자동으로 이어집니다.
      </p>
      <ul className="flex flex-col gap-1.5">
        {tracks.map((t, i) => {
          const playing = playingId === t.id;
          return (
            <li key={t.id}>
              <button
                type="button"
                onClick={() => void play(t)}
                className={`flex w-full items-center gap-3 rounded-xl border px-3 py-2.5 text-left transition ${
                  playing
                    ? "border-yellow-400 bg-yellow-50"
                    : "border-neutral-200 bg-white hover:border-yellow-300"
                }`}
              >
                <span className="w-7 shrink-0 text-center text-xs" style={{ color: SUB }}>
                  {playing ? "🎵" : i + 1}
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
