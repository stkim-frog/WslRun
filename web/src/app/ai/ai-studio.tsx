"use client";

import { useCallback, useEffect, useRef, useState, useTransition } from "react";
import {
  RESPKEY_PENDING,
  generateResponseKeyPair,
} from "@/lib/resp-crypto";
import { suggestBgm } from "@/lib/bgm";
import { BgmSelect } from "../bgm-select";
import { createInvitation } from "../actions";

// AI 초대장 만들기 — 3단계 마법사 (앱 99_Template/AI.모바일 화면 시안과 동일 흐름)
// Step1 모임 종류·화풍 선택 → Step2 AI 인사말·일시·정원·장소 입력 →
// Step3 AI 시안 선택 → E2EE 초대장 생성. 생성 이미지는 R2 wslrun-images/ai/.

const CATEGORIES = [
  "🎄 크리스마스", "🍻 팀 회식", "🥂 연말 파티", "🎂 생일 축하", "🏃 동호회 모임",
  "🍱 소풍/피크닉", "⛺ 캠핑", "🥾 등산/트레킹", "🎬 영화 감상", "🎲 보드게임",
  "☕ 브런치/카페", "⚽ 운동/스포츠", "🎨 전시회/공연", "🏖️ 당일치기", "📚 독서모임",
];

const STYLES = [
  { value: "warm", label: "따뜻한 일러스트" },
  { value: "minimal", label: "미니멀 플랫" },
  { value: "dreamy", label: "감성 수채화" },
  { value: "modern", label: "모던 지오메트릭" },
  { value: "festive", label: "화려한 축제" },
  { value: "vintage", label: "빈티지 포스터" },
  { value: "japanese", label: "일본풍 일러스트" },
  { value: "oil", label: "유화풍" },
  { value: "line", label: "라인 아트" },
  { value: "cute", label: "귀여운 캐릭터" },
  { value: "neon", label: "네온 사이버" },
  { value: "clay", label: "클레이 공예" },
  { value: "pixel", label: "픽셀 아트" },
  { value: "sketch", label: "연필 스케치" },
  { value: "pop", label: "팝아트" },
  { value: "blueprint", label: "블루프린트" },
  { value: "webtoon", label: "만화풍" },
  { value: "render3d", label: "3D 일러스트" },
  { value: "papercut", label: "페이퍼컷" },
  { value: "chalk", label: "칠판 아트" },
] as const;

// 카테고리별 추천 화풍 — 추천 목록을 먼저 보여주고 전체 화풍도 선택 가능
const RECOMMENDED: Record<string, string[]> = {
  "🎄 크리스마스": ["festive", "vintage", "pop"],
  "🍻 팀 회식": ["warm", "neon", "modern"],
  "🥂 연말 파티": ["festive", "neon", "pop"],
  "🎂 생일 축하": ["festive", "cute", "render3d"],
  "🏃 동호회 모임": ["dreamy", "line", "sketch"],
  "🍱 소풍/피크닉": ["vintage", "japanese", "papercut"],
  "⛺ 캠핑": ["vintage", "papercut", "minimal"],
  "🥾 등산/트레킹": ["vintage", "sketch", "minimal"],
  "🎬 영화 감상": ["blueprint", "line", "minimal"],
  "🎲 보드게임": ["pixel", "webtoon", "cute"],
  "☕ 브런치/카페": ["japanese", "clay", "papercut"],
  "⚽ 운동/스포츠": ["modern", "pop", "neon"],
  "🎨 전시회/공연": ["oil", "blueprint", "pop"],
  "🏖️ 당일치기": ["japanese", "render3d", "neon"],
  "📚 독서모임": ["line", "sketch", "papercut"],
};

// 카테고리/키워드에 맞춘 AI 추천 인사말 템플릿
const GREETING_TEMPLATES: Record<string, string[]> = {
  "🎄 크리스마스": [
    "올해도 따뜻한 크리스마스가 될 수 있도록, 소중한 분들을 초대합니다.",
    "트리 아래에서 소중한 사람들과 잊지 못할 추억을 만들어요.",
    "눈 내리는 겨울밤, 함께 모여 따뜻한 시간을 보내요.",
  ],
  "🍻 팀 회식": [
    "올해도 수고 많으셨습니다. 팀원들과 편안한 회식 자리를 마련했어요.",
    "고된 일상 뒤, 맛있는 음식과 함께하는 팀의 시간이 될 거예요.",
    "함께 웃고 이야기 나눌 즐거운 회식에 초대합니다.",
  ],
  "🥂 연말 파티": [
    "한 해를 마무리하는 특별한 파티에 초대합니다.",
    "올해의 감사를 담아, 함께 잊지 못할 밤을 준비했어요.",
    "떠나는 해를 빛내줄 파티, 함께해 주세요.",
  ],
  "🎂 생일 축하": [
    "생일을 진심으로 축하합니다! 소중한 분들과 함께 기뻐하고 싶어요.",
    "케이크 자르고 소원 빌 시간, 함께해 주세요.",
    "특별한 날을 함께 축하해 줄 소중한 분들을 초대합니다.",
  ],
  "🏃 동호회 모임": [
    "좋아하는 것을 함께 나누는 모임에 초대합니다.",
    "함께 운동하고 이야기 나눌 즐거운 시간이에요.",
    "같은 취향을 가진 분들과의 만남, 기대됩니다.",
  ],
  "🍱 소풍/피크닉": [
    "잔디 위에서 맛있는 음식과 웃음 가득한 소풍이에요.",
    "도시를 벗어나 특별한 하루, 함께 떠나요.",
    "맑은 날씨 아래 함께하는 피크닉, 초대합니다.",
  ],
  "⛺ 캠핑": [
    "별이 쏟아지는 밤, 모닥불 앞에서 소중한 추억을 만들어요.",
    "숲속에서 보내는 특별한 캠핑, 함께해 주세요.",
    "자연 속에서 함께하는 캠핑의 즐거움에 초대합니다.",
  ],
  "🥾 등산/트레킹": [
    "함께 정상까지 오르는 즐거운 시간이 될 거예요.",
    "좋은 공기와 멋진 전망, 함께 누려요.",
    "함께 걷는 즐거움, 산행 모임에 초대합니다.",
  ],
  "🎬 영화 감상": [
    "좋은 영화와 좋은 사람들, 함께 관람 모임에 초대합니다.",
    "스크린 앞에서 즐거운 시간 보내요.",
    "함께 감상하고 이야기 나누는 영화의 밤이에요.",
  ],
  "🎲 보드게임": [
    "보드게임 한 판 어때요? 즐거운 게임의 밤에 초대합니다.",
    "함께 웃고 경쟁하는 재미있는 시간이에요.",
    "게임으로 시작되는 즐거운 모임, 함께해요.",
  ],
  "☕ 브런치/카페": [
    "맛있는 브런치와 좋은 대화, 여유로운 시간을 함께해요.",
    "따뜻한 카페에서 소중한 분들과 여유를 즐겨요.",
    "느긋한 오후, 맛있는 음식과 함께해요.",
  ],
  "⚽ 운동/스포츠": [
    "함께 땀 흘리고 즐기는 스포츠 모임에 초대합니다.",
    "팀워크가 빛나는 즐거운 시간, 함께해요.",
    "함께 운동하며 보내는 활기찬 시간이에요.",
  ],
  "🎨 전시회/공연": [
    "좋은 작품과 공연을 함께 감상하는 시간을 마련했어요.",
    "예술과 문화의 즐거움, 함께 나눠요.",
    "감성적인 시간을 함께할 분들을 초대합니다.",
  ],
  "🏖️ 당일치기": [
    "도시를 벗어나 당일치기 여행, 함께 떠나요.",
    "가까운 곳에서 특별한 하루를 보내요.",
    "함께 떠나는 짧고 즐거운 여행에 초대합니다.",
  ],
  "📚 독서모임": [
    "좋은 책과 깊은 대화, 독서모임에 초대합니다.",
    "함께 읽고 나누는 지적인 시간이 될 거예요.",
    "책 이야기로 시작되는 따뜻한 모임이에요.",
  ],
};

function greetingList(category: string, phrase: string): string[] {
  const base = GREETING_TEMPLATES[category] ?? Object.values(GREETING_TEMPLATES)[0];
  const kw = phrase.trim();
  if (!kw) return base;
  const short = kw.length > 20 ? `${kw.slice(0, 20)}…` : kw;
  return [base[0], `‘${short}’ — 이런 분위기의 자리를 마련했어요. 함께해 주세요!`, base[2]];
}

const input =
  "w-full rounded-md border border-neutral-300 bg-white px-3 py-2 text-sm dark:border-neutral-700 dark:bg-neutral-900";

interface GalleryItem {
  name: string;
  url: string;
}

export function AiStudio() {
  const [step, setStep] = useState(0);
  const [category, setCategory] = useState(CATEGORIES[0]);
  const [style, setStyle] = useState<string>("warm");
  const [phrase, setPhrase] = useState("");
  const [greetingIndex, setGreetingIndex] = useState(0);
  const [showAllStyles, setShowAllStyles] = useState(false);

  // Step2 입력값
  const [title, setTitle] = useState("");
  const [eventAt, setEventAt] = useState("");
  const [capacity, setCapacity] = useState("");
  const [placeName, setPlaceName] = useState("");
  const [placeAddress, setPlaceAddress] = useState("");
  const [placeUrl, setPlaceUrl] = useState("");
  const [bgm, setBgm] = useState("");
  // BGM 자동 추천 — 카테고리+키워드로 선택, 사용자가 직접 바꾸면 자동 해제
  const bgmAuto = useRef(true);
  const [description, setDescription] = useState(greetingList(CATEGORIES[0], "")[0]);

  // Step3 — 시안 후보
  const [candidates, setCandidates] = useState<string[]>([]);
  const [selected, setSelected] = useState(-1);
  const [pending, setPending] = useState(false);
  const [submitting, startSubmit] = useTransition();
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const [gallery, setGallery] = useState<GalleryItem[]>([]);
  const [loadingGallery, setLoadingGallery] = useState(true);
  const [aiGreetings, setAiGreetings] = useState<string[]>([]);
  const [greetingsLoading, setGreetingsLoading] = useState(false);
  const [greetingAttempt, setGreetingAttempt] = useState(0);
  // AI 일러스트 미리보기 — 테마 단계 버튼 클릭 시 생성 (테마+화풍 조합별 캐시)
  const [previewImage, setPreviewImage] = useState<string | null>(null);
  const [previewLoading, setPreviewLoading] = useState(false);
  const previewImages = useRef<Record<string, string>>({});
  const previewKeyRef = useRef("");
  // 안내 메시지 자동 입력 추적 — 기본 문구/이전 AI값일 때만 덮어씀 (사용자 수정 보존)
  const initialDesc = useRef(description);
  const descAuto = useRef("");
  const descRef = useRef(description);
  // 사용자가 안내 메시지를 직접 수정했는지 — true면 AI 자동 입력 차단 (수정 내용 보존)
  const descTouched = useRef(false);

  useEffect(() => {
    previewKeyRef.current = `${category}|${style}`;
  }, [category, style]);
  useEffect(() => {
    descRef.current = description;
  }, [description]);

  // BGM 자동 추천 — 카테고리+인사말 키워드로 선택 (사용자 수동 변경 전까지)
  useEffect(() => {
    if (bgmAuto.current) setBgm(suggestBgm(`${category} ${phrase}`));
  }, [category, phrase]);

  const loadGallery = useCallback(async () => {
    try {
      const res = await fetch("/api/ai-images");
      const data = (await res.json()) as {
        ok?: boolean;
        images?: { name: string; url: string }[];
      };
      setGallery(data.ok ? (data.images ?? []) : []);
    } catch {
      // 목록 조회 실패는 무시
    } finally {
      setLoadingGallery(false);
    }
  }, []);

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 마운트 시 갤러리 1회 로드
    void loadGallery();
  }, [loadGallery]);

  // 정보 입력(step 1) 진입 시 AI 인사말 생성 — 실패 시 템플릿 폴백
  // 인사말 키워드가 없으면 생성/표시하지 않음 (키워드 입력 시에만 추천)
  useEffect(() => {
    if (step !== 1 || phrase.trim().length === 0) return;
    let cancelled = false;
    const timer = setTimeout(() => {
      setGreetingsLoading(true);
      fetch("/api/generate-greeting", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          category: category.replace(/^[^\w가-힣]+/u, ""),
          style: STYLES.find((s) => s.value === style)?.label ?? style,
          phrase: phrase.trim(),
          attempt: greetingAttempt,
        }),
      })
        .then((r) => r.json())
        .then((data) => {
          if (cancelled) return;
          if (data?.ok === true && Array.isArray(data.greetings)) {
            const list = (data.greetings as unknown[]).filter(
              (s): s is string => typeof s === "string",
            );
            if (list.length > 0) {
              setAiGreetings(list);
              setGreetingIndex(0);
              // 안내 메시지란 자동 입력 — 사용자가 직접 수정하지 않았고
              // 기본 문구/이전 AI 자동값일 때만 덮어씀
              if (
                !descTouched.current &&
                (descRef.current === initialDesc.current ||
                  descRef.current === descAuto.current)
              ) {
                descAuto.current = list[0];
                setDescription(list[0]);
              }
            }
          }
        })
        .catch(() => {})
        .finally(() => {
          if (!cancelled) setGreetingsLoading(false);
        });
    }, 0);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [step, category, style, phrase, greetingAttempt]);

  async function generate() {
    setPending(true);
    setError(null);
    try {
      const phraseParts = [
        category.replace(/^[^\w가-힣]+/u, ""),
        phrase.trim(),
      ]
        .filter(Boolean)
        .join(", ");
      const cat = category.replace(/^[^\w가-힣]+/u, "");
      const res = await fetch("/api/generate-image", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          theme: style,
          phrase: phraseParts.slice(0, 100),
          title: title.trim().slice(0, 60),
          category: cat,
          fresh: true,
          exclude: candidates,
        }),
      });
      const data = (await res.json()) as { ok?: boolean; url?: string };
      if (!data.ok || !data.url) {
        setError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
        return;
      }
      setCandidates((prev) => {
        const next = [...prev, data.url!];
        setSelected(next.length - 1);
        return next;
      });
      void loadGallery();
    } catch {
      setError("이미지 생성에 실패했습니다. 잠시 후 다시 시도해주세요.");
    } finally {
      setPending(false);
    }
  }

  function validateStep2(): boolean {
    if (!title.trim()) return fail("모임 이름을 입력해주세요.");
    if (!eventAt) return fail("일시를 선택해주세요.");
    const n = Number(capacity);
    if (!Number.isInteger(n) || n <= 0) return fail("정원을 입력해주세요.");
    setMessage(null);
    return true;
  }

  function fail(msg: string): boolean {
    setMessage(msg);
    return false;
  }

  function submit() {
    if (selected < 0 || selected >= candidates.length) {
      setMessage("먼저 AI 이미지를 생성해주세요.");
      return;
    }
    if (!validateStep2()) return;

    startSubmit(async () => {
      // 응답 E2EE 키쌍 — create 폼의 RespKeyField와 동일한 방식
      let responsePubkey = "";
      try {
        const { privateJwk, publicB64 } = await generateResponseKeyPair();
        window.localStorage.setItem(RESPKEY_PENDING, JSON.stringify(privateJwk));
        responsePubkey = publicB64;
      } catch {
        // 키 생성 실패 시 필드 없이 제출 — 서버가 response_pubkey 없는 초대장 생성
      }

      const fd = new FormData();
      fd.set("title", title.trim());
      fd.set("event_at", new Date(eventAt).toISOString());
      fd.set("capacity", capacity);
      fd.set("description", description.trim());
      fd.set("place_name", placeName.trim());
      fd.set("place_address", placeAddress.trim());
      fd.set("place_url", placeUrl.trim());
      if (bgm) fd.set("bgm", bgm);
      fd.set("ai_image_url", candidates[selected]);
      if (responsePubkey) fd.set("response_pubkey", responsePubkey);

      await createInvitation(fd);
    });
  }

  const selectedUrl =
    selected >= 0 && selected < candidates.length ? candidates[selected] : null;

  // 테마+화풍에 맞는 AI 일러스트 미리보기 — 버튼 클릭 시에만 생성, 조합별 캐시
  function generatePreview(force = false) {
    const key = `${category}|${style}`;
    const cached = previewImages.current[key];
    if (!force && cached) {
      setPreviewImage(cached);
      return;
    }
    setPreviewLoading(true);
    if (!force) setPreviewImage(null);
    const cat = category.replace(/^[^\w가-힣]+/u, "");
    fetch("/api/generate-image", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        theme: style,
        phrase: cat.slice(0, 100),
        category: cat,
        fresh: force,
        exclude: previewImage ? [previewImage] : [],
      }),
    })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        if (d?.ok && typeof d.url === "string") {
          previewImages.current[key] = d.url;
          if (previewKeyRef.current === key) setPreviewImage(d.url);
        }
      })
      .catch(() => {})
      .finally(() => setPreviewLoading(false));
  }

  function styleButton(value: string, label: string) {
    const isSelected = style === value;
    return (
      <button
        key={value}
        type="button"
        onClick={() => {
          setStyle(value);
          // 화풍 변경 시 미리보기는 해당 조합의 캐시 이미지로 교체
          setPreviewImage(previewImages.current[`${category}|${value}`] ?? null);
        }}
        className={`shrink-0 whitespace-nowrap rounded-md border px-2 py-1.5 text-xs ${
          isSelected
            ? "border-yellow-500 bg-yellow-50 font-bold text-neutral-900 dark:bg-yellow-950/40 dark:text-neutral-100"
            : "border-neutral-200 text-neutral-600 dark:border-neutral-700 dark:text-neutral-300"
        }`}
      >
        {label}
      </button>
    );
  }

  return (
    <div className="flex flex-col gap-4">
      {/* 단계 표시 — 단계 사이 연결선 */}
      <div className="flex items-center px-1 text-base">
        {["테마", "정보입력", "확인"].map((label, i) => (
          <div key={label} className="contents">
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
              {label}
            </span>
          </div>
        ))}
      </div>

      {step === 0 && (
        <div className="rounded-md border border-neutral-200 p-3 dark:border-neutral-800">
          <p className="mb-2 text-sm font-bold text-neutral-700 dark:text-neutral-300">
            어떤 모임인가요?
          </p>
          {/* 3줄 가로 스크롤 그리드 — 3개 컬럼을 가로로 나열 */}
          <div
            className="mb-4 flex gap-2 overflow-x-auto pb-1"
          >
            {[0, 1, 2].map((row) => (
              <div key={row} className="flex shrink-0 flex-col gap-2">
                {CATEGORIES.filter((_, i) => i % 3 === row).map((cat) => (
                  <button
                    key={cat}
                    type="button"
                    onClick={() => {
                      setCategory(cat);
                      // 테마 변경 시 미리보기는 해당 조합의 캐시 이미지로 교체
                      setPreviewImage(previewImages.current[`${cat}|${style}`] ?? null);
                    }}
                    className={`block w-24 shrink-0 truncate rounded-full px-1 py-1 text-center text-xs font-bold ${
                      category === cat
                        ? "bg-yellow-400 text-neutral-900"
                        : "bg-neutral-100 text-neutral-600 dark:bg-neutral-800 dark:text-neutral-300"
                    }`}
                  >
                    {cat}
                  </button>
                ))}
              </div>
            ))}
          </div>
          {/* 카테고리별 추천 화풍 — 1줄 가로 스크롤 */}
          <p className="mb-1.5 mt-3 text-sm font-bold text-neutral-700 dark:text-neutral-300">
            ⭐ {category} 에 어울리는 화풍
          </p>
          <div className="mb-1.5 flex gap-2 overflow-x-auto pb-1">
            {(RECOMMENDED[category] ?? []).map((value) => {
              const s = STYLES.find((t) => t.value === value);
              if (!s) return null;
              return styleButton(s.value, `⭐ ${s.label}`);
            })}
          </div>
          {/* 전체 화풍 — 접기/펼치기 */}
          <button
            type="button"
            onClick={() => setShowAllStyles((v) => !v)}
            className="mb-1 mt-1 flex w-full items-center justify-between rounded-md px-1 py-1 text-left"
          >
            <span className="text-sm font-bold text-neutral-700 dark:text-neutral-300">
              전체 화풍
            </span>
            <span className="flex items-center gap-0.5 text-xs text-neutral-400">
              {showAllStyles ? "접기" : `보기 (${STYLES.length})`}
              <span>{showAllStyles ? "▲" : "▼"}</span>
            </span>
          </button>
          {showAllStyles && (
            <div className="mb-3 grid grid-cols-2 gap-2">
              {STYLES.map((s) => styleButton(s.value, s.label))}
            </div>
          )}
          <input
            value={phrase}
            onChange={(e) => setPhrase(e.target.value)}
            placeholder="분위기 키워드 (선택, 예: 삼겹살, 불꽃놀이, 케이크)"
            maxLength={100}
            className={`${input} mt-3`}
          />

          {/* AI 일러스트 미리보기 — 탭하면 테마+화풍으로 생성 */}
          {previewImage && (
            <>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={previewImage}
                alt="AI 일러스트 미리보기"
                className="mt-3 h-40 w-full rounded-lg object-cover"
              />
              <p className="mt-1 text-xs text-neutral-400">
                ✨ 테마+화풍에 맞게 AI가 생성한 일러스트입니다. 실제 초대장
                시안은 다음 단계에서 만듭니다.
              </p>
            </>
          )}
          {!previewImage && previewLoading && (
            <div className="mt-3 flex h-40 w-full items-center justify-center rounded-lg border border-neutral-200 text-xs text-neutral-400 dark:border-neutral-800">
              AI 일러스트 생성 중…
            </div>
          )}
          <button
            type="button"
            onClick={() => generatePreview(!!previewImage)}
            disabled={previewLoading}
            className="mt-3 flex w-full items-center gap-2 rounded-md border border-neutral-300 px-3 py-2.5 text-left text-sm text-neutral-700 disabled:opacity-50 dark:border-neutral-700 dark:text-neutral-200"
          >
            <span>✨</span>
            {previewLoading
              ? "AI 일러스트 생성 중…"
              : previewImage
                ? "AI 일러스트 다시 생성"
                : "AI 일러스트 미리보기"}
          </button>
        </div>
      )}

      {step === 1 && (
        <div className="rounded-md border border-neutral-200 p-3 dark:border-neutral-800">
          <div className="flex flex-col gap-2">
            <input
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="모임 이름 *"
              maxLength={60}
              className={input}
            />
            <input
              type="datetime-local"
              value={eventAt}
              onChange={(e) => setEventAt(e.target.value)}
              className={input}
              aria-label="일시"
            />
            <input
              value={capacity}
              onChange={(e) => setCapacity(e.target.value)}
              placeholder="정원 * (예: 5)"
              inputMode="numeric"
              className={input}
            />
            <input
              value={placeName}
              onChange={(e) => setPlaceName(e.target.value)}
              placeholder="장소"
              className={input}
            />
            <input
              value={placeAddress}
              onChange={(e) => setPlaceAddress(e.target.value)}
              placeholder="주소 (카카오지도 자동링크)"
              className={input}
            />
            <input
              value={placeUrl}
              onChange={(e) => setPlaceUrl(e.target.value)}
              placeholder="홈페이지 링크 (선택)"
              className={input}
            />
            <BgmSelect
              value={bgm}
              onChange={(v) => {
                bgmAuto.current = false;
                setBgm(v);
              }}
              className={input}
            />
          </div>

          {/* 💬 안내 메시지 — 만들기 탭과 동일 구성: 키워드 + AI 추천 인사말 + 입력란 */}
          <p className="mb-1 mt-3 flex items-center gap-2 text-sm font-bold text-neutral-700 dark:text-neutral-300">
            💬 안내 메시지
            {phrase.trim().length > 0 && (
              <span className="text-xs font-normal text-neutral-400">
                ✨ AI 추천 (탭하여 적용)
                {greetingsLoading && " · 생성 중…"}
              </span>
            )}
            {phrase.trim().length > 0 && (
              <button
                type="button"
                onClick={() => setGreetingAttempt((v) => v + 1)}
                disabled={greetingsLoading}
                className="ml-auto flex items-center gap-1 text-xs font-normal text-neutral-500 hover:text-neutral-800 disabled:opacity-50 dark:text-neutral-400 dark:hover:text-neutral-200"
              >
                ↻ 다른 추천
              </button>
            )}
          </p>
          <input
            value={phrase}
            onChange={(e) => setPhrase(e.target.value)}
            placeholder="인사말 키워드 (선택) — 예: 삼겹살, 불꽃놀이, 감성적인 밤"
            aria-label="인사말 키워드"
            maxLength={100}
            className={`${input} mb-2`}
          />
          {phrase.trim().length > 0 && (
          <div className="mb-2 flex gap-2 overflow-x-auto pb-1">
            {(aiGreetings.length > 0 ? aiGreetings : greetingList(category, phrase)).map((g, i) => (
              <button
                key={i}
                type="button"
                onClick={() => {
                  setGreetingIndex(i);
                  setDescription(g);
                }}
                className={`w-64 shrink-0 rounded-md border p-3 text-left text-xs leading-relaxed ${
                  greetingIndex === i
                    ? "border-yellow-500 bg-yellow-50 dark:bg-yellow-950/40"
                    : "border-neutral-200 dark:border-neutral-700"
                }`}
              >
                {g}
              </button>
            ))}
          </div>
          )}
          <textarea
            value={description}
            onChange={(e) => {
              descTouched.current = true;
              setDescription(e.target.value);
            }}
            placeholder="안내 메시지"
            aria-label="안내 메시지"
            rows={3}
            className={input}
          />
        </div>
      )}

      {step === 2 && (
        <div className="flex flex-col gap-3">
          <div className="flex items-center justify-between">
            <p className="text-sm font-bold text-neutral-700 dark:text-neutral-300">
              생성된 AI 시안
            </p>
            <button
              type="button"
              onClick={generate}
              disabled={pending}
              className="text-xs font-bold text-neutral-600 disabled:opacity-50 dark:text-neutral-300"
            >
              {pending ? "생성 중..." : "↻ 다시 생성"}
            </button>
          </div>

          {pending && candidates.length === 0 && (
            <div className="flex h-48 items-center justify-center rounded-md bg-neutral-100 dark:bg-neutral-800">
              <p className="text-xs text-neutral-500">AI가 이미지를 그리고 있습니다...</p>
            </div>
          )}

          {!pending && candidates.length === 0 && (
            <div className="flex h-48 flex-col items-center justify-center gap-2 rounded-md border border-dashed border-neutral-300 text-center dark:border-neutral-700">
              <p className="text-xs text-neutral-500">
                아직 생성된 시안이 없습니다.
                <br />
                &quot;다시 생성&quot;을 눌러 이미지를 만들어주세요.
              </p>
              <button
                type="button"
                onClick={generate}
                className="rounded-md bg-yellow-400 px-4 py-2 text-xs font-bold text-neutral-900"
              >
                ✨ 첫 시안 만들기
              </button>
            </div>
          )}

          {selectedUrl && (
            <>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={selectedUrl}
                alt="선택된 AI 시안"
                className="w-full rounded-md object-cover"
              />
              {candidates.length > 1 && (
                <div className="flex gap-2 overflow-x-auto pb-1">
                  {candidates.map((url, i) => (
                    <button
                      key={url}
                      type="button"
                      onClick={() => setSelected(i)}
                      className={`h-16 w-16 shrink-0 overflow-hidden rounded-md border-2 ${
                        i === selected ? "border-yellow-500" : "border-transparent"
                      }`}
                    >
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      <img src={url} alt={`시안 ${i + 1}`} className="h-full w-full object-cover" />
                    </button>
                  ))}
                </div>
              )}
            </>
          )}

          {error && <p className="text-xs text-red-600">{error}</p>}

          <div className="flex items-start gap-2 rounded-md border border-blue-200 bg-blue-50 p-3 dark:border-blue-900 dark:bg-blue-950/40">
            <span className="text-sm">🔒</span>
            <p className="text-xs leading-relaxed text-blue-900 dark:text-blue-200">
              [종단간 암호화 - E2EE] 기술로 서버 관리자도 볼 수 없어요. 안전하게 보호됩니다.
            </p>
          </div>

          {!loadingGallery && gallery.length > 0 && (
            <div>
              <p className="mb-2 text-xs font-bold text-neutral-600 dark:text-neutral-300">
                이전에 만든 이미지
              </p>
              <div className="flex gap-2 overflow-x-auto pb-1">
                {gallery.map((item) => (
                  <button
                    key={item.name}
                    type="button"
                    onClick={() => {
                      setCandidates((prev) => {
                        const next = [...prev, item.url];
                        setSelected(next.length - 1);
                        return next;
                      });
                    }}
                    className="h-16 w-16 shrink-0 overflow-hidden rounded-md"
                    title="시안으로 추가"
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={item.url} alt="이전 생성 이미지" className="h-full w-full object-cover" />
                  </button>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {message && <p className="text-xs text-red-600">{message}</p>}

      {/* 하단 네비게이션 */}
      <div className="flex gap-2">
        {step > 0 && (
          <button
            type="button"
            onClick={() => setStep((s) => s - 1)}
            className="rounded-md border border-neutral-300 px-4 py-2.5 text-sm font-bold text-neutral-700 dark:border-neutral-700 dark:text-neutral-200"
          >
            이전
          </button>
        )}
        {step < 2 ? (
          <button
            type="button"
            onClick={() => {
              setMessage(null);
              if (step === 1 && !validateStep2()) return;
              setStep((s) => s + 1);
            }}
            className="flex-1 rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900 disabled:opacity-50"
          >
            {step === 0 ? "다음: 정보입력" : "AI 생성하기"}
          </button>
        ) : (
          <button
            type="button"
            onClick={submit}
            disabled={submitting}
            className="flex-[3] rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900 disabled:opacity-50"
          >
            {submitting ? "생성 중..." : "💬 만들기"}
          </button>
        )}
      </div>
    </div>
  );
}
