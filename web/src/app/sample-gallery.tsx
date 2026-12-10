"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { bgmTracksByGenre, bgmUrl } from "@/lib/bgm";
import { orderedCategories } from "@/lib/ai-styles";
import { useCurrentMonth } from "@/lib/use-current-month";

// 홈 화면 "테마별 미리보기" — 샘플 초대장 카드 가로 갤러리.
// page.tsx(서버)에서 invitation 데이터를 조회해 samples prop으로 전달.
// 레이아웃: 카테고리 칩(전체+15종) + 실사 사진 줄 + AI 일러스트 줄 + AI 실사사진 줄 (각각 가로 스크롤)
export interface SampleCard {
  slug: string;
  category: string;
  kind: "photo" | "ai" | "ai-photo";
  title: string;
  eventAt: string;
  placeName: string | null;
  imageUrl: string | null;
}

const KIND_BADGE: Record<string, string> = {
  photo: "✍️ 직접 만든 당신만의 초대장",
  ai: "AI가 그려주는 감성 초대장",
  "ai-photo": "AI가 찍어주는 실사 초대장",
};

const ROW_LABEL: Record<string, string> = {
  photo: "📷 실사 사진",
  ai: "🎨 AI 일러스트",
  "ai-photo": "📷 AI 실사사진",
};

const ALL = "전체";

// BGM 샘플 쇼케이스 — 장르당 1곡씩, 가로 1줄 스크롤, 탭하여 미리듣기.
// 하나의 Audio로 동시 재생 1개만 유지한다.
function BgmShowcase() {
  const audioRef = useRef<HTMLAudioElement | null>(null);
  const [playingId, setPlayingId] = useState<string | null>(null);

  useEffect(
    () => () => {
      audioRef.current?.pause();
    },
    [],
  );

  function toggle(id: string) {
    const url = bgmUrl(id);
    if (!url) return;
    if (playingId === id) {
      audioRef.current?.pause();
      setPlayingId(null);
      return;
    }
    if (!audioRef.current) {
      audioRef.current = new Audio();
      audioRef.current.loop = true;
    }
    audioRef.current.src = url;
    void audioRef.current
      .play()
      .then(() => setPlayingId(id))
      .catch(() => setPlayingId(null));
  }

  // 장르별 첫 트랙 1곡씩 — bgmTracksByGenre() 순서 유지
  const samples = bgmTracksByGenre()
    .filter((g) => g.tracks.length > 0)
    .map((g) => g.tracks[0]);

  return (
    <div className="mt-1 flex gap-1.5 overflow-x-auto pb-1">
      {samples.map((t) => {
        const playing = playingId === t.id;
        return (
          <button
            key={t.id}
            type="button"
            onClick={() => toggle(t.id)}
            className={`flex shrink-0 items-center gap-1 rounded-full border px-3 py-1.5 text-[11.5px] font-semibold ${
              playing
                ? "border-neutral-900 bg-neutral-900 text-white dark:border-neutral-100 dark:bg-neutral-100 dark:text-neutral-900"
                : "border-neutral-200 bg-white text-neutral-700 dark:border-neutral-700 dark:bg-neutral-800 dark:text-neutral-200"
            }`}
          >
            <span>{playing ? "⏸" : "▶"}</span>
            <span className="max-w-40 truncate">{t.label}</span>
          </button>
        );
      })}
    </div>
  );
}

export function SampleGallery({ samples }: { samples: SampleCard[] }) {
  const month = useCurrentMonth();
  const present = new Set(samples.map((s) => s.category));
  // 카테고리 칩 — 월별 부스트 순서 (ai-styles orderedCategories) 우선, 목록 외 카테고리는 뒤에
  const ordered = orderedCategories(month);
  const categories = [
    ...ordered.filter((c) => present.has(c)),
    ...[...present].filter((c) => !ordered.includes(c)),
  ];
  const [active, setActive] = useState(ALL);
  const chips = [ALL, ...categories];

  const filter = (kind: string) =>
    samples.filter(
      (s) =>
        s.kind === kind && (active === ALL || s.category === active),
    );
  const photos = filter("photo");
  const ais = filter("ai");
  const aiPhotos = filter("ai-photo");

  if (samples.length === 0) return null;

  const renderRow = (kind: string, items: SampleCard[]) => {
    if (items.length === 0) return null;
    return (
      <div className="mt-2.5">
        <p className="mb-1.5 text-[11px] font-bold text-neutral-500 dark:text-neutral-400">
          {ROW_LABEL[kind]}
        </p>
        <div className="flex gap-3 overflow-x-auto pb-1">
          {items.map((s) => (
            <Link
              key={s.slug + s.kind}
              href={`/i/${encodeURIComponent(s.slug)}`}
              className="w-[calc(50%-6px)] shrink-0 overflow-hidden rounded-2xl border border-neutral-200 bg-white shadow-sm transition-transform active:scale-[0.97] dark:border-neutral-700 dark:bg-neutral-900"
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
                <span className="absolute left-1.5 top-1.5 max-w-[85%] truncate rounded-full bg-black/55 px-2 py-0.5 text-[9.5px] font-bold text-white">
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
      </div>
    );
  };

  return (
    <section className="mt-4.5">
      <p className="mb-0.5 text-sm font-bold text-neutral-700 dark:text-neutral-300">
        🙌 이런 모임도 만들 수 있어요
      </p>
      <p className="mb-2 text-[12px] font-medium text-neutral-500 dark:text-neutral-400">
        나만의 스타일로, 직접 또는 AI로 만들기 — 예시 이미지
      </p>
      {/* 테마 칩 — 가로 스크롤 (전체 + 카테고리) */}
      <div className="mb-1 flex gap-1.5 overflow-x-auto pb-1">
        {chips.map((c) => (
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

      {renderRow("photo", photos)}
      {renderRow("ai", ais)}
      {renderRow("ai-photo", aiPhotos)}

      <p className="mt-2 text-[11.5px] font-bold text-neutral-500 dark:text-neutral-400">
        🎵 배경음악도 분위기에 맞춰 AI가 추천해줘요
      </p>
      {/* BGM 샘플 — 장르별 가로 스크롤, 탭하여 미리듣기 */}
      <BgmShowcase />
      <p className="mt-2 text-[11px] leading-relaxed text-neutral-400 dark:text-neutral-500">
        ※ 샘플 이미지는 예시입니다 · 내 사진 업로드, Pixabay 검색, AI 생성 지원
      </p>
    </section>
  );
}
