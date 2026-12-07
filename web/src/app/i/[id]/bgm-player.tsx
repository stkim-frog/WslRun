"use client";

import { useEffect, useRef, useState } from "react";

// 초대장 배경음악 재생 버튼 — 모바일 자동재생 정책상 사용자 탭으로 시작.
// 재생 중 페이지 이탈/숨김 시 일시정지, 탭 전환 시 상태 유지.
export function BgmPlayer({ src, label }: { src: string; label: string }) {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const [playing, setPlaying] = useState(false);

  useEffect(() => {
    const audio = new Audio(src);
    audio.loop = true;
    audio.preload = "none";
    audioRef.current = audio;
    const onEnd = () => setPlaying(false);
    audio.addEventListener("ended", onEnd);
    return () => {
      audio.pause();
      audio.removeEventListener("ended", onEnd);
      audioRef.current = null;
    };
  }, [src]);

  // 탭 숨김 시 일시정지 — 배터리/데이터 절약
  useEffect(() => {
    function onVis() {
      if (document.hidden && audioRef.current && !audioRef.current.paused) {
        audioRef.current.pause();
        setPlaying(false);
      }
    }
    document.addEventListener("visibilitychange", onVis);
    return () => document.removeEventListener("visibilitychange", onVis);
  }, []);

  function toggle() {
    const audio = audioRef.current;
    if (!audio) return;
    if (playing) {
      audio.pause();
      setPlaying(false);
    } else {
      void audio.play().then(() => setPlaying(true)).catch(() => {});
    }
  }

  return (
    <button
      type="button"
      onClick={toggle}
      className="flex w-full items-center justify-center gap-2 rounded-md border border-neutral-300 py-2.5 text-sm font-bold text-neutral-700 active:bg-neutral-50 dark:border-neutral-600 dark:text-neutral-200 dark:active:bg-neutral-800"
      aria-pressed={playing}
    >
      <span aria-hidden>{playing ? "⏸" : "🎵"}</span>
      {playing ? `${label} 정지` : `🎵 ${label} 듣기`}
    </button>
  );
}
