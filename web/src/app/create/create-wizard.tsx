"use client";

import { useEffect, useRef, useState } from "react";
import { createInvitation } from "../actions";
import { RespKeyField } from "./resp-key-field";
import { PrivacyImageField } from "./privacy-image-field";
import type { ImageFieldHandle } from "../image-field";
import { PixabayPicker } from "../pixabay-picker";
import { BgmSelect } from "../bgm-select";
import { NoImageDialog } from "../no-image-dialog";
import { suggestBgm } from "@/lib/bgm";
import { orderedCategories } from "@/lib/ai-styles";
import { useCurrentMonth } from "@/lib/use-current-month";
import { CategoryChipGrid } from "@/components/category-chip-grid";

// 만들기 3단계 위저드 — 테마+사진 → 정보 입력 → 확인 (AI 탭 마법사와 동일 흐름)
// 비활성 단계는 hidden으로 숨기되 DOM에는 유지 — required 검증/폼 제출값 보존

const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-base dark:border-neutral-700 dark:bg-neutral-900";
const label = "block text-sm font-medium mb-1";
const DEFAULT_GUIDE =
  "소중한 사람들과 따뜻한 시간 나누고 싶어 작은 자리를 준비했습니다.\n맛있는 음식과 즐거운 이야기가 가득한 밤, 가벼운 마음으로 오셔서 함께 즐겨주세요!";

const STEPS = ["모임", "정보입력", "확인"];

interface Summary {
  title: string;
  eventAt: string;
  capacity: string;
  placeName: string;
  placeUrl: string;
  placeAddress: string;
  description: string;
}

export function CreateWizard({ ai }: { ai?: string | null }) {
  const month = useCurrentMonth();
  const [step, setStep] = useState(0);
  const [summary, setSummary] = useState<Summary | null>(null);
  // 직접 업로드 사진 로컬 미리보기 — ImageField의 object URL (확인 단계 이미지 표시용)
  const [uploadPreview, setUploadPreview] = useState<string | null>(null);
  const [imageMode, setImageMode] = useState<"private" | "public">("private");
  const [imageFile, setImageFile] = useState<string | null>(null);
  const [stepError, setStepError] = useState<string | null>(null);
  const [category, setCategory] = useState(() => orderedCategories(month)[0]);
  const [description, setDescription] = useState(DEFAULT_GUIDE);
  const [keyword, setKeyword] = useState("");
  const [greetings, setGreetings] = useState<string[]>([]);
  const [greetingsLoading, setGreetingsLoading] = useState(false);
  const [greetingIndex, setGreetingIndex] = useState(-1);
  // BGM — 카테고리+키워드로 자동 추천, 사용자가 직접 바꾸면 자동 해제
  const [bgm, setBgm] = useState("");
  const bgmAuto = useRef(true);
  // 사진 없이 만들기 확인 팝업
  const [noImageConfirm, setNoImageConfirm] = useState(false);
  // 사진 소스 탭 — upload(직접 업로드) / pixabay(실사 사진 검색)
  // AI 일러스트 생성은 /ai 스튜디오 전용 — 직접 만들기에서는 노출하지 않음
  const [photoSource, setPhotoSource] = useState<"upload" | "pixabay">(
    "upload",
  );
  const [pixabayOpen, setPixabayOpen] = useState(false);
  const [pixabayPreview, setPixabayPreview] = useState<string | null>(null);
  // AI 사진 추천 — 테마+분위기(context)로 Pixabay 후보를 자동 추천
  const [photoContext, setPhotoContext] = useState("");
  // AI 원클릭 작성 — 한 줄 설명 → 초대장 폼 프리필
  const [oneLiner, setOneLiner] = useState("");
  const [composeLoading, setComposeLoading] = useState(false);
  const [composeMsg, setComposeMsg] = useState<string | null>(null);
  const [suggestions, setSuggestions] = useState<
    { id: number; thumb: string; full: string }[]
  >([]);
  const [suggestQuery, setSuggestQuery] = useState("");
  const [suggestLoading, setSuggestLoading] = useState(false);
  const [pickedSuggestId, setPickedSuggestId] = useState<number | null>(null);
  // 추천 사진 탭 시 박스 아래에 표시하는 확대 미리보기 URL
  const [suggestPreview, setSuggestPreview] = useState<string | null>(null);
  const suggestAbort = useRef<AbortController | null>(null);
  const imageFieldRef = useRef<ImageFieldHandle>(null);
  const formRef = useRef<HTMLFormElement>(null);
  const fetchedFor = useRef("");
  // AI 자동 입력값 추적 — 사용자가 직접 수정했는지 판별 + 최신 description 참조
  const autoGreeting = useRef("");
  const descRef = useRef(description);
  // 사용자가 안내 메시지를 직접 수정했는지 — true면 AI 자동 입력 차단 (수정 내용 보존)
  const descTouched = useRef(false);

  useEffect(() => {
    descRef.current = description;
  }, [description]);

  // BGM 자동 추천 — 카테고리/키워드 변경 시 어울리는 트랙 선택 (수동 변경 전까지)
  useEffect(() => {
    if (bgmAuto.current) setBgm(suggestBgm(`${category} ${keyword}`));
  }, [category, keyword]);

  // 테마·사진/정보 입력 단계에서 AI 추천 인사말 표시 — 테마+키워드별 1회만 생성
  // 키워드 입력 시 0.5초 디바운스, 결과는 안내 메시지란에 자동 입력
  useEffect(() => {
    if (step > 1) return;
    const cat = category.replace(/^[^\w가-힣]+/, "");
    const phrase = keyword.trim();
    const dedupe = `${cat}|${phrase}`;
    if (fetchedFor.current === dedupe) return;
    let cancelled = false;
    const timer = setTimeout(() => {
      fetchedFor.current = dedupe;
      setGreetingsLoading(true);
      fetch("/api/generate-greeting", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ category: cat, style: "", phrase }),
      })
        .then((r) => (r.ok ? r.json() : null))
        .then((d) => {
          if (!cancelled && d?.ok && Array.isArray(d.greetings)) {
            const list = d.greetings.filter(
              (g: unknown) => typeof g === "string",
            ) as string[];
            if (list.length) {
              setGreetings(list);
              // 안내 메시지란 자동 입력 — 사용자가 직접 수정하지 않았고
              // 기본 문구/이전 AI값일 때만 덮어씀
              if (
                !descTouched.current &&
                (descRef.current === DEFAULT_GUIDE ||
                  descRef.current === autoGreeting.current)
              ) {
                autoGreeting.current = list[0];
                setDescription(list[0]);
              }
            }
          }
        })
        .catch(() => {})
        .finally(() => {
          if (!cancelled) setGreetingsLoading(false);
        });
    }, phrase ? 500 : 0);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [step, category, keyword]);

  function field(name: string): string {
    const el = formRef.current?.elements.namedItem(name);
    return el instanceof HTMLInputElement || el instanceof HTMLTextAreaElement
      ? el.value.trim()
      : "";
  }

  function infoValid(): boolean {
    if (!field("title")) return false;
    if (!field("event_at")) return false;
    const cap = Number(field("capacity"));
    return Number.isInteger(cap) && cap > 0;
  }

  function goNext() {
    setStepError(null);
    if (step === 1 && !infoValid()) {
      setStepError("모임 이름, 일시, 정원(1 이상)을 확인해주세요.");
      return;
    }
    if (step === 1 && formRef.current) {
      const f = new FormData(formRef.current);
      const v = (k: string) => String(f.get(k) ?? "").trim();
      setSummary({
        title: v("title"),
        eventAt: v("event_at"),
        capacity: v("capacity"),
        placeName: v("place_name"),
        placeUrl: v("place_url"),
        placeAddress: v("place_address"),
        description: v("description"),
      });
    }
    setStep((s) => s + 1);
  }

  // AI 사진 추천 — 테마/분위기 변경 시 0.8초 디바운스 후 재검색
  // (이전 요청은 abort — 최신 입력만 반영)
  useEffect(() => {
    if (step !== 0) return;
    const timer = setTimeout(() => {
      suggestAbort.current?.abort();
      const ac = new AbortController();
      suggestAbort.current = ac;
      setSuggestLoading(true);
      fetch("/api/pixabay-suggest", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          category,
          context: photoContext.trim(),
        }),
        signal: ac.signal,
      })
        .then((r) => (r.ok ? r.json() : null))
        .then((d) => {
          if (d?.ok && Array.isArray(d.photos)) {
            setSuggestions(d.photos);
            setSuggestQuery(typeof d.query === "string" ? d.query : "");
            setSuggestPreview(null);
          }
        })
        .catch(() => {})
        .finally(() => {
          if (!ac.signal.aborted) setSuggestLoading(false);
        });
    }, 800);
    return () => clearTimeout(timer);
  }, [step, category, photoContext]);

  // AI 원클릭 작성 — 한 줄 입력을 /api/ai-compose로 구조화 → 폼 프리필 후 정보입력 단계로
  async function runCompose() {
    const text = oneLiner.trim();
    if (!text || composeLoading) return;
    setComposeLoading(true);
    setComposeMsg(null);
    try {
      const res = await fetch("/api/ai-compose", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ text, kind: "invitation" }),
      });
      const d = (await res.json()) as {
        ok?: boolean;
        data?: {
          title?: string | null;
          event_at?: string | null;
          capacity?: number | null;
          place_name?: string | null;
          place_address?: string | null;
          category?: string;
          description?: string;
          photo_context?: string | null;
        };
      };
      const v = d?.data;
      if (!res.ok || !d?.ok || !v?.description) {
        setComposeMsg("AI 작성에 실패했습니다. 다시 시도해주세요.");
        return;
      }
      if (v.category) setCategory(v.category);
      if (v.photo_context) setPhotoContext(v.photo_context);
      if (v.description) {
        // AI가 채운 인사말은 사용자 수정으로 간주 — 자동 덮어쓰기 차단
        descTouched.current = true;
        setDescription(v.description);
      }
      // uncontrolled input 프리필
      const setField = (name: string, val: string | number | null) => {
        const el = formRef.current?.elements.namedItem(name);
        if (el instanceof HTMLInputElement) {
          el.value = val == null ? "" : String(val);
        }
      };
      setField("title", v.title ?? null);
      setField("event_at", v.event_at ?? null);
      setField("capacity", v.capacity ?? null);
      setField("place_name", v.place_name ?? null);
      setField("place_address", v.place_address ?? null);
      setComposeMsg(
        "✨ AI가 내용을 채웠습니다 — 잘못된 부분은 수정해주세요.",
      );
      setStep(1);
    } catch {
      setComposeMsg("네트워크 오류로 AI 작성에 실패했습니다.");
    } finally {
      setComposeLoading(false);
    }
  }

  // 첨부/선택된 이미지 유무 — 사진 업로드·Pixabay·AI 스튜디오 이미지 중 하나
  const hasImage = !!(imageFile || ai);

  // Pixabay 선택 — URL → Blob → File → ImageField public 경로로 주입 (E2EE 우회)
  async function handlePixabaySelect(fullUrl: string, name: string) {
    try {
      const res = await fetch(fullUrl);
      if (!res.ok) throw new Error("fetch failed");
      const blob = await res.blob();
      const file = new File([blob], name, {
        type: blob.type || "image/jpeg",
      });
      setPixabayPreview((old) => {
        if (old) URL.revokeObjectURL(old);
        return URL.createObjectURL(blob);
      });
      await imageFieldRef.current?.injectPublicFile(file);
    } catch {
      window.alert("사진을 가져오지 못했습니다. 다시 시도해주세요.");
    }
  }

  const photoLabel = imageFile
    ? `업로드됨 (${imageFile}) · ${imageMode === "private" ? "🔒 비공개" : "공개"}`
    : ai
      ? "✨ AI 이미지"
      : "없음";

  // AI 추천 인사말 카드 + 안내 메시지 입력란 — 두 단계 공용
  function greetingSection() {
    return (
      <div>
        <p className="mb-1 flex items-center gap-2 text-sm font-bold text-neutral-700 dark:text-neutral-300">
          💬 안내 메시지
          <span className="text-xs font-normal text-neutral-400">
            ✨ AI 추천 (탭하여 적용)
            {greetingsLoading && " · 생성 중…"}
          </span>
        </p>
        <input
          className={`${input} mb-2`}
          placeholder="인사말 키워드 (선택) — 예: 삼겹살, 불꽃놀이, 감성적인 밤"
          aria-label="인사말 키워드"
          value={keyword}
          onChange={(e) => setKeyword(e.target.value)}
        />
        {greetings.length > 0 && (
          <div className="mb-2 flex gap-2 overflow-x-auto pb-1">
            {greetings.map((g, i) => (
              <button
                key={i}
                type="button"
                onClick={() => {
                  setGreetingIndex(i);
                  setDescription(g);
                }}
                className={`w-60 shrink-0 rounded-lg border p-3 text-left text-xs leading-relaxed transition-colors ${
                  greetingIndex === i
                    ? "border-yellow-500 bg-yellow-50 dark:bg-yellow-950"
                    : "border-neutral-200 bg-neutral-50 hover:border-yellow-400 dark:border-neutral-800 dark:bg-neutral-900"
                }`}
              >
                {g}
              </button>
            ))}
          </div>
        )}
        <textarea
          id="description"
          name="description"
          aria-label="안내 메시지"
          rows={6}
          className={input}
          value={description}
          onChange={(e) => {
            descTouched.current = true;
            setDescription(e.target.value);
          }}
        />
      </div>
    );
  }

  function row(k: string, v: string) {
    return (
      <div key={k} className="flex gap-2 py-1 text-sm">
        <span className="w-[4.5rem] shrink-0 text-neutral-400">{k}</span>
        <span className="min-w-0 flex-1 break-words text-neutral-700 dark:text-neutral-200">
          {v || "-"}
        </span>
      </div>
    );
  }

  return (
    <div className="flex flex-1 flex-col">
      {/* 단계 표시 — 단계 사이 연결선 */}
      <div className="mt-6 flex items-center px-1 text-base">
        {STEPS.map((s, i) => (
          <div key={s} className="contents">
            {i > 0 && (
              <div
                className={`mx-2 h-0.5 flex-1 ${
                  i <= step ? "bg-yellow-500" : "bg-neutral-300 dark:bg-neutral-700"
                }`}
              />
            )}
            <span
              className={
                i === step
                  ? "font-bold text-neutral-900 dark:text-neutral-100"
                  : i < step
                    ? "font-bold text-yellow-600"
                    : "text-neutral-400"
              }
            >
              {s}
            </span>
          </div>
        ))}
      </div>

      <form
        ref={formRef}
        action={createInvitation}
        className="flex flex-1 flex-col gap-3 pt-1"
      >
        <RespKeyField />

        {/* Step0 — 모임 카테고리 (AI 인사말 추천 기준) + 사진 업로드 */}
        <div className={step === 0 ? "flex flex-col gap-3" : "hidden"}>
          {/* AI 입력 보조 — 한 줄 설명 → 폼 프리필 (정성초대장의 AI는 '채우기' 역할) */}
          <div className="rounded-lg border border-yellow-200 bg-yellow-50/60 p-3.5 dark:border-yellow-900 dark:bg-yellow-950/30">
            <p className="mb-1 text-sm font-bold text-neutral-700 dark:text-neutral-300">
              ✨ AI로 빠르게 채우기
            </p>
            <p className="mb-2 text-[11px] text-neutral-400">
              모임을 한 줄로 적으면 AI가 제목·일시·장소·인사말을 채워드립니다
            </p>
            <div className="flex gap-2">
              <input
                value={oneLiner}
                onChange={(e) => setOneLiner(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") {
                    e.preventDefault();
                    void runCompose();
                  }
                }}
                placeholder="예: 다음 주 토요일 저녁 강남에서 회사 동료 10명 회식"
                aria-label="한 줄 모임 설명"
                className={input}
              />
              <button
                type="button"
                onClick={() => void runCompose()}
                disabled={composeLoading || !oneLiner.trim()}
                className="shrink-0 rounded-md bg-yellow-400 px-3 py-2 text-xs font-bold text-neutral-900 disabled:opacity-50"
              >
                {composeLoading ? "채우는 중…" : "AI 채우기"}
              </button>
            </div>
            {composeMsg && (
              <p className="mt-1.5 text-[11px] text-neutral-500 dark:text-neutral-400">
                {composeMsg}
              </p>
            )}
          </div>

          {/* 테마 블록 — 2줄 가로 스크롤 */}
          <div className="rounded-lg border border-neutral-200 p-3.5 dark:border-neutral-800">
            <p className="mb-2 text-sm font-bold text-neutral-700 dark:text-neutral-300">
              🧩 어떤 모임인가요?
            </p>
            {/* AI 초대장 테마 단계와 동일 배치/크기 — 3줄 가로 스크롤, 스크롤바는 칩 아래 별도 줄 */}
            <div className="pb-2">
              <CategoryChipGrid
                categories={orderedCategories(month)}
                selected={category}
                onSelect={setCategory}
              />
            </div>
            <p className="mt-1 text-right text-[11px] text-neutral-400">
              ‹ 좌우로 밀어 전체 테마 보기 ›
            </p>
          </div>

          {/* 사진 블록 */}
          <div className="flex flex-col gap-3 rounded-lg border border-neutral-200 p-3.5 dark:border-neutral-800">
          {ai && (
            <>
              <input type="hidden" name="ai_image_url" value={ai} />
              <p className="rounded-md bg-yellow-50 px-3 py-2 text-xs text-neutral-700 dark:bg-yellow-950 dark:text-neutral-300">
                ✨ AI 이미지 스튜디오에서 선택한 이미지가 적용됩니다. 사진을
                업로드하면 업로드한 사진이 우선합니다.
              </p>
            </>
          )}
          {/* AI 사진 추천 — 테마+분위기 기반 Pixabay 후보 (수동 업로드보다 상단) */}
          <div className="rounded-lg border border-yellow-200 bg-yellow-50/60 px-3 py-2.5 dark:border-yellow-900 dark:bg-yellow-950/30">
            <p className="mb-1 text-[13px] font-bold text-neutral-600 dark:text-neutral-300">
              🤖 조금 기다리면 AI가 사진을 추천해요
            </p>
            {suggestQuery && (
              <p className="mb-1.5 text-xs font-normal text-neutral-400">
                “{suggestQuery}”
              </p>
            )}
            <input
              value={photoContext}
              onChange={(e) => setPhotoContext(e.target.value)}
              placeholder="분위기·원하는 사진을 적어주세요 (예: 생일잔치, 축하파티)"
              aria-label="사진 분위기 입력"
              className={input}
            />
            {suggestLoading && suggestions.length === 0 && (
              <p className="mt-2 text-[11px] text-neutral-400">
                테마와 분위기에 맞는 사진을 고르는 중…
              </p>
            )}
            {suggestions.length > 0 && (
              <div className="mt-1.5 flex gap-1.5 overflow-x-auto pb-1">
                {suggestions.map((p) => (
                  <button
                    key={p.id}
                    type="button"
                    onClick={() => {
                      setPickedSuggestId(p.id);
                      setSuggestPreview(p.full);
                      void handlePixabaySelect(p.full, `pixabay-${p.id}.jpg`);
                    }}
                    className={`relative h-[68px] w-[68px] shrink-0 overflow-hidden rounded-lg border-2 transition ${
                      pickedSuggestId === p.id
                        ? "border-yellow-500 ring-2 ring-yellow-300"
                        : "border-transparent hover:border-yellow-300"
                    }`}
                    title="이 사진 사용"
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={p.thumb}
                      alt=""
                      loading="lazy"
                      className="h-full w-full object-cover"
                    />
                    <span className="absolute inset-x-0 bottom-0 bg-black/50 py-0.5 text-center text-[9px] text-white">
                      사용
                    </span>
                  </button>
                ))}
              </div>
            )}
            {/* 추천 사진 탭 시 확대 미리보기 — 박스 아래 큰 이미지 */}
            {suggestPreview && (
              // eslint-disable-next-line @next/next/no-img-element
              <img
                src={suggestPreview}
                alt="추천 사진 미리보기"
                className="mt-2 h-44 w-full rounded-lg object-cover"
              />
            )}
            <p className="mt-1 text-[11px] leading-relaxed text-neutral-400">
              입력할 때마다 테마에 맞는 실사 사진을 다시 추천합니다. 마음에
              드는 사진을 탭하면 첨부됩니다.
            </p>
          </div>

          {/* 사진 소스 탭 — 내 사진 / Pixabay (직접 업로드 전용 영역) */}
          <p className="text-sm font-bold text-neutral-700 dark:text-neutral-300">
            🖼️ 개인사진을 올려주세요 (선택)
          </p>
          <div className="flex gap-1 rounded-lg bg-neutral-100 p-1 dark:bg-neutral-800">
            {(
              [
                ["upload", "📷 내 사진"],
                ["pixabay", "🖼️ Pixabay"],
              ] as const
            ).map(([key, label]) => (
              <button
                key={key}
                type="button"
                onClick={() => setPhotoSource(key)}
                className={`flex-1 rounded-md px-2 py-1.5 text-xs font-bold transition ${
                  photoSource === key
                    ? "bg-white text-neutral-900 shadow-sm dark:bg-neutral-700 dark:text-neutral-100"
                    : "text-neutral-500 hover:text-neutral-700 dark:text-neutral-400"
                }`}
              >
                {label}
              </button>
            ))}
          </div>

          {/* 내 사진 업로드 탭 — Pixabay 주입을 위해 항상 마운트, 다른 탭에선 숨김 */}
          <div className={photoSource === "upload" ? "" : "hidden"}>
            <PrivacyImageField
              ref={imageFieldRef}
              className="w-full text-sm"
              onModeChange={setImageMode}
              onFileChange={setImageFile}
              onPreviewUrlChange={setUploadPreview}
            />
          </div>

          {/* Pixabay 실사 사진 탭 — 공개 경로로만 첨부 (암호화 불필요) */}
          {photoSource === "pixabay" && (
            <div className="flex flex-col gap-2">
              {imageFile && pixabayPreview && (
                /* eslint-disable-next-line @next/next/no-img-element */
                <img
                  src={pixabayPreview}
                  alt="Pixabay 선택 사진"
                  className="h-40 w-full rounded-lg object-cover"
                />
              )}
              <button
                type="button"
                onClick={() => setPixabayOpen(true)}
                className="flex w-full items-center justify-center gap-2 rounded-md border border-neutral-300 px-3 py-2.5 text-sm font-bold text-neutral-700 dark:border-neutral-700 dark:text-neutral-200"
              >
                🖼️ Pixabay에서 사진 찾기
              </button>
              {imageFile && pixabayPreview && (
                <p className="text-xs text-neutral-400">
                  Pixabay 사진이 첨부되었습니다. 공개 이미지로 업로드됩니다.
                </p>
              )}
              <p className="text-xs text-neutral-400">
                Pixabay 사진은 누구나 쓸 수 있는 무료 스톡 이미지라 암호화 없이
                공개 이미지로 저장됩니다.
              </p>
            </div>
          )}

          <p className="text-xs text-neutral-400">
            사진 없이도 초대장을 만들 수 있습니다. 다음 단계에서 정보를 입력하세요.
          </p>
          </div>

          {/* 안내 메시지 블록 */}
          <div className="rounded-lg border border-neutral-200 p-3.5 dark:border-neutral-800">
            {greetingSection()}
          </div>
        </div>

        {/* Step1 — 정보 입력 */}
        <div className={step === 1 ? "flex flex-col gap-3" : "hidden"}>
          {composeMsg && (
            <p className="rounded-md bg-yellow-50 px-3 py-2 text-[11px] text-neutral-600 dark:bg-yellow-950 dark:text-neutral-300">
              {composeMsg}
            </p>
          )}
          <div>
            <label className={label} htmlFor="title">모임 이름 *</label>
            <input id="title" name="title" required className={input} placeholder="토요일 저녁 BBQ" />
          </div>
          <div>
            <label className={label} htmlFor="event_at">일시 *</label>
            <input id="event_at" name="event_at" type="datetime-local" required className={input} />
          </div>
          <div>
            <label className={label} htmlFor="capacity">정원 *</label>
            <input id="capacity" name="capacity" type="number" min={1} required className={input} placeholder="20" />
          </div>
          <div>
            <label className={label} htmlFor="place_name">장소</label>
            <input id="place_name" name="place_name" className={input} placeholder="강남역 근처 OO" />
          </div>
          <div>
            <label className={label} htmlFor="place_url">홈페이지 링크</label>
            <input id="place_url" name="place_url" type="url" className={input} placeholder="https://example.com" />
          </div>
          <div>
            <label className={label} htmlFor="place_address">주소</label>
            <input id="place_address" name="place_address" className={input} placeholder="서울 강남구 ..." />
            <p className="mt-1 text-xs text-neutral-500">
              입력한 주소는 카카오지도와 자동링크 됩니다
            </p>
          </div>
          <div>
            <label className={label} htmlFor="bgm">배경음악 (선택)</label>
            <BgmSelect
              id="bgm"
              className={`${input} flex-1`}
              value={bgm}
              onChange={(v) => {
                bgmAuto.current = false;
                setBgm(v);
              }}
            />
            <p className="mt-1 text-xs text-neutral-500">
              초대장 페이지에서 방문자가 재생할 수 있는 음악입니다. 듣기로 미리 들어볼 수 있습니다.
            </p>
          </div>
          {greetingSection()}
        </div>

        {/* Step2 — 확인 */}
        <div className={step === 2 ? "rounded-md border border-neutral-200 p-3 dark:border-neutral-800" : "hidden"}>
          <p className="mb-2 text-sm font-bold text-neutral-700 dark:text-neutral-300">
            📋 초대장 미리보기
          </p>
          {/* 적용될 이미지 — Pixabay/직접 업로드는 로컬 미리보기, AI 이미지는 URL */}
          {(pixabayPreview ?? uploadPreview ?? (!imageFile ? ai : null)) && (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              src={(pixabayPreview ?? uploadPreview ?? ai) as string}
              alt="초대장 이미지 미리보기"
              className="mb-2 h-36 w-full rounded-lg object-cover"
            />
          )}
          <div className="divide-y divide-neutral-100 dark:divide-neutral-800">
            {summary && (
              <>
                {row("모임 이름", summary.title)}
                {row(
                  "일시",
                  summary.eventAt
                    ? new Date(summary.eventAt).toLocaleString("ko-KR", {
                        month: "long",
                        day: "numeric",
                        weekday: "short",
                        hour: "2-digit",
                        minute: "2-digit",
                      })
                    : "",
                )}
                {row("정원", summary.capacity ? `${summary.capacity}명` : "")}
                {row("장소", summary.placeName)}
                {row("주소", summary.placeAddress)}
                {row("링크", summary.placeUrl)}
                {row("사진", photoLabel)}
              </>
            )}
          </div>
          {summary?.description && (
            <p className="mt-2 whitespace-pre-line border-t border-neutral-100 pt-2 text-xs leading-relaxed text-neutral-500 dark:border-neutral-800 dark:text-neutral-400">
              {summary.description}
            </p>
          )}
        </div>

        {stepError && <p className="text-xs text-red-600">{stepError}</p>}

        {/* 하단 네비게이션 */}
        <div className="mt-4 flex gap-2">
          {step > 0 && (
            <button
              type="button"
              onClick={() => {
                setStepError(null);
                setStep((s) => s - 1);
              }}
              className="rounded-md border border-neutral-300 px-4 py-2.5 text-sm font-bold text-neutral-700 dark:border-neutral-700 dark:text-neutral-200"
            >
              이전
            </button>
          )}
          {step < 2 ? (
            <button
              type="button"
              onClick={goNext}
              className="flex-1 rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900"
            >
              {step === 0 ? "다음: 정보입력" : "다음: 확인"}
            </button>
          ) : (
            <button
              type="button"
              onClick={() => {
                // 사진/일러스트가 없으면 카톡 공유 시 기본 이미지가 쓰인다고 안내
                if (hasImage) formRef.current?.requestSubmit();
                else setNoImageConfirm(true);
              }}
              className="flex-[3] rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900"
            >
              만들기
            </button>
          )}
        </div>
      </form>

      <PixabayPicker
        open={pixabayOpen}
        onSelect={(url, name) => {
          setPixabayOpen(false);
          void handlePixabaySelect(url, name);
        }}
        onClose={() => setPixabayOpen(false)}
      />

      <NoImageDialog
        open={noImageConfirm}
        onCancel={() => setNoImageConfirm(false)}
        onConfirm={() => {
          setNoImageConfirm(false);
          formRef.current?.requestSubmit();
        }}
      />
    </div>
  );
}
