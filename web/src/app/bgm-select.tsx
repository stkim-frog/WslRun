"use client";

import { useEffect, useRef, useState } from "react";
import { bgmTracksByGenre, bgmUrl } from "@/lib/bgm";

// BGM 선택 드롭다운 + 미리듣기 버튼 — 만들기/AI 위저드 공용.
// value/onChange가 있으면 controlled, 없으면 form submit용 name만으로 동작.
export function BgmSelect({
  id,
  name = "bgm",
  value,
  onChange,
  className,
}: {
  id?: string;
  name?: string;
  value?: string;
  onChange?: (v: string) => void;
  className?: string;
}) {
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  const [playing, setPlaying] = useState(false);
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const [uncontrolled, setUncontrolled] = useState("");
  const current = value ?? uncontrolled;
  const url = bgmUrl(current || null);
  const isPlaying = playing && previewUrl === url && url !== null;

  // 선택 변경/언마운트 시 미리듣기 정지 — 재생 중 URL이 바뀌면 버튼도 자동으로 '듣기'로 복귀
  useEffect(() => {
    audioRef.current?.pause();
  }, [current]);
  useEffect(() => {
    return () => audioRef.current?.pause();
  }, []);

  function togglePreview() {
    if (!url) return;
    if (isPlaying) {
      audioRef.current?.pause();
      setPlaying(false);
      return;
    }
    if (!audioRef.current) {
      const audio = new Audio();
      audio.loop = true;
      audioRef.current = audio;
    }
    audioRef.current.src = url;
    setPreviewUrl(url);
    void audioRef.current
      .play()
      .then(() => setPlaying(true))
      .catch(() => setPlaying(false));
  }

  return (
    <div className="flex items-center gap-2">
      <select
        id={id}
        name={name}
        value={value}
        onChange={(e) => {
          const v = e.target.value;
          if (value === undefined) setUncontrolled(v);
          onChange?.(v);
        }}
        className={`min-w-0 flex-1 ${className ?? ""}`}
        aria-label="배경음악"
      >
        <option value="">배경음악: 없음</option>
        {bgmTracksByGenre().map((g) => (
          <optgroup key={g.genre} label={g.label}>
            {g.tracks.map((t) => (
              <option key={t.id} value={t.id}>
                🎵 {t.label}
              </option>
            ))}
          </optgroup>
        ))}
      </select>
      <button
        type="button"
        onClick={togglePreview}
        disabled={!url}
        className="shrink-0 rounded-md border border-neutral-300 px-3 text-sm font-bold text-neutral-700 disabled:opacity-40 dark:border-neutral-600 dark:text-neutral-200"
      >
        {isPlaying ? "⏸ 정지" : "▶ 듣기"}
      </button>
    </div>
  );
}
