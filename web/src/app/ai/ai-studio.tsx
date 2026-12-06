"use client";

import { useCallback, useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { getBrowserSupabase } from "@/lib/browser-supabase";

// AI 장소 이미지 스튜디오 — 테마+문구로 생성하고 갤러리(버킷 ai/ 폴더)에서
// 이전 생성물을 골라 초대장에 사용. 생성 이미지는 공개 버킷 place-images/ai/.

const BUCKET = "place-images";
const AI_PREFIX = "ai/";

const THEMES = [
  { value: "warm", label: "따뜻한 모임" },
  { value: "minimal", label: "미니멀" },
  { value: "festive", label: "화려한 축제" },
  { value: "dreamy", label: "감성적인" },
  { value: "modern", label: "모던한 모임" },
] as const;

const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-900";

interface GalleryItem {
  name: string;
  url: string;
  createdAt: string;
}

export function AiStudio() {
  const router = useRouter();
  const [theme, setTheme] = useState<string>("warm");
  const [phrase, setPhrase] = useState("");
  const [title, setTitle] = useState("");
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [latest, setLatest] = useState<string | null>(null);
  const [gallery, setGallery] = useState<GalleryItem[]>([]);
  const [loadingGallery, setLoadingGallery] = useState(true);

  const loadGallery = useCallback(async () => {
    try {
      const supabase = getBrowserSupabase();
      const { data } = await supabase.storage
        .from(BUCKET)
        .list(AI_PREFIX, {
          limit: 48,
          sortBy: { column: "created_at", order: "desc" },
        });
      const items = (data ?? [])
        .filter((f) => f.name.endsWith(".jpg") || f.name.endsWith(".png"))
        .map((f) => ({
          name: f.name,
          url: supabase.storage.from(BUCKET).getPublicUrl(`${AI_PREFIX}${f.name}`).data.publicUrl,
          createdAt: f.created_at ?? "",
        }));
      setGallery(items);
    } catch {
      // 목록 조회 실패는 무시 — 생성 기능은 그대로 사용 가능
    } finally {
      setLoadingGallery(false);
    }
  }, []);

  useEffect(() => {
    void loadGallery();
  }, [loadGallery]);

  async function generate() {
    setPending(true);
    setError(null);
    setLatest(null);
    try {
      const res = await fetch("/api/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          theme,
          phrase: phrase.trim().slice(0, 100),
          title: title.trim().slice(0, 60),
        }),
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      if (!data.ok || !data.url) {
        setError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      setLatest(data.url);
      void loadGallery();
    } catch {
      setError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setPending(false);
    }
  }

  function useInInvitation(url: string) {
    router.push(`/create?ai=${encodeURIComponent(url)}`);
  }

  return (
    <div className="flex flex-col gap-4">
      <div className="rounded-md border border-neutral-200 p-3 dark:border-neutral-800">
        <div className="mb-2 flex gap-2">
          <select
            value={theme}
            onChange={(e) => setTheme(e.target.value)}
            className={input}
            aria-label="이미지 테마"
          >
            {THEMES.map((t) => (
              <option key={t.value} value={t.value}>
                {t.label}
              </option>
            ))}
          </select>
          <input
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder="모임 이름 (선택)"
            maxLength={60}
            className={`${input} flex-1`}
          />
        </div>
        <input
          value={phrase}
          onChange={(e) => setPhrase(e.target.value)}
          placeholder="분위기/장면 묘사 (선택, 예: 따뜻한 저녁 식사)"
          maxLength={100}
          className={`${input} mb-2`}
        />
        <button
          type="button"
          onClick={generate}
          disabled={pending}
          className="w-full rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900 disabled:opacity-50"
        >
          {pending ? "생성 중... (10~30초)" : "✨ AI 이미지 생성"}
        </button>
        {error && <p className="mt-2 text-xs text-red-600">{error}</p>}
        {latest && (
          <div className="mt-3">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={latest}
              alt="방금 생성된 이미지"
              className="w-full rounded-md object-cover"
            />
            <button
              type="button"
              onClick={() => useInInvitation(latest)}
              className="mt-2 w-full rounded-md bg-neutral-900 py-2 text-sm font-bold text-white dark:bg-neutral-100 dark:text-neutral-900"
            >
              이 이미지로 초대장 만들기
            </button>
          </div>
        )}
      </div>

      <div>
        <p className="mb-2 text-sm font-bold text-neutral-700 dark:text-neutral-300">
          생성된 이미지 ({gallery.length})
        </p>
        {loadingGallery ? (
          <p className="text-xs text-neutral-500">불러오는 중...</p>
        ) : gallery.length === 0 ? (
          <p className="text-xs text-neutral-500">
            아직 생성된 이미지가 없습니다.
          </p>
        ) : (
          <div className="grid grid-cols-3 gap-2">
            {gallery.map((item) => (
              <button
                key={item.name}
                type="button"
                onClick={() => useInInvitation(item.url)}
                className="group relative overflow-hidden rounded-md"
                title="탭하면 초대장 만들기로 이동"
              >
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img
                  src={item.url}
                  alt="AI 생성 이미지"
                  loading="lazy"
                  className="aspect-square w-full object-cover"
                />
                <span className="absolute inset-x-0 bottom-0 bg-black/50 py-1 text-[10px] font-bold text-white opacity-0 transition group-hover:opacity-100">
                  초대장에 사용
                </span>
              </button>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
