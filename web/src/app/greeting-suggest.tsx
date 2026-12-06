"use client";

import { useEffect, useRef, useState } from "react";

// 인사말 AI 추천 — 만들기 화면의 안내메시지 기능과 동일 구성:
// 키워드 입력 → /api/generate-greeting → 추천 문구 칩, 탭하면 부모가 인사말에 삽입.
// onAutoPick: 생성된 첫 문구 — 부모가 "아직 기본 템플릿 상태"일 때만 적용 판단.

/// 추천 문구를 인사말 텍스트에 삽입 — '참석 여부' 안내 앞에 배치, 없으면 끝에 추가
export function insertGreeting(text: string, phrase: string): string {
  const marker = "참석 여부를 알려주세요";
  const idx = text.indexOf(marker);
  if (idx >= 0) return `${text.slice(0, idx)}${phrase}\n\n${text.slice(idx)}`;
  const t = text.trim();
  return t ? `${t}\n\n${phrase}` : phrase;
}

/// 이전에 삽입된 AI 문구 제거 — 다른 추천 선택/자동 갱신 시 중복 방지
export function removeGreeting(text: string, prev: string | null): string {
  if (!prev) return text;
  return text
    .split(prev)
    .join("")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

export function GreetingSuggest({
  context,
  onPick,
  onAutoPick,
}: {
  /** 모임 종류/제목 — generate-greeting API의 category로 전달 */
  context: string;
  /** 추천 문구 탭 시 호출 */
  onPick: (phrase: string) => void;
  /** 새 추천 세트의 첫 문구 — 자동 입력 후보 (부모가 적용 여부 판단) */
  onAutoPick?: (phrase: string) => void;
}) {
  const [keyword, setKeyword] = useState("");
  const [greetings, setGreetings] = useState<string[]>([]);
  const [loading, setLoading] = useState(false);
  const fetchedFor = useRef("");

  // 키워드 입력 시 0.6초 디바운스 후 AI 인사말 생성 — context+키워드별 1회
  useEffect(() => {
    const phrase = keyword.trim();
    const dedupe = `${context}|${phrase}`;
    if (fetchedFor.current === dedupe) return;
    let cancelled = false;
    const timer = setTimeout(() => {
      fetchedFor.current = dedupe;
      setLoading(true);
      fetch("/api/generate-greeting", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          category: context || "모임",
          style: "",
          phrase,
        }),
      })
        .then((r) => (r.ok ? r.json() : null))
        .then((d) => {
          if (cancelled || !d?.ok || !Array.isArray(d.greetings)) return;
          const list = d.greetings.filter(
            (g: unknown) => typeof g === "string",
          ) as string[];
          if (list.length) {
            setGreetings(list);
            onAutoPick?.(list[0]);
          }
        })
        .catch(() => {})
        .finally(() => {
          if (!cancelled) setLoading(false);
        });
    }, phrase ? 600 : 0);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [context, keyword]);

  return (
    <div className="mt-2">
      <input
        value={keyword}
        onChange={(e) => setKeyword(e.target.value)}
        placeholder="인사말 키워드 (선택) — 예: 삼겹살, 불꽃놀이"
        aria-label="인사말 키워드"
        className="w-full rounded-md border border-neutral-300 bg-white px-2 py-1.5 text-xs dark:border-neutral-600 dark:bg-neutral-900"
      />
      {loading && (
        <p className="mt-1 text-[11px] text-neutral-400">✨ AI 추천 문구 생성 중…</p>
      )}
      {greetings.length > 0 && (
        <div className="mt-1.5 flex gap-1.5 overflow-x-auto pb-1">
          {greetings.map((g, i) => (
            <button
              key={i}
              type="button"
              onClick={() => onPick(g)}
              className="w-48 shrink-0 rounded-md border border-neutral-200 bg-neutral-50 px-2 py-1.5 text-left text-[11px] leading-snug text-neutral-600 hover:border-yellow-400 dark:border-neutral-700 dark:bg-neutral-900 dark:text-neutral-300"
            >
              {g}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
