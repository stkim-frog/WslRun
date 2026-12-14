"use client";

import { useCallback, useEffect, useRef, useState, useTransition } from "react";
import {
  RESPKEY_PENDING,
  generateResponseKeyPair,
} from "@/lib/resp-crypto";
import { suggestBgm } from "@/lib/bgm";
import {
  AI_IMAGE_STYLES as IMAGE_STYLES,
  AI_STYLES as STYLES,
  orderedCategories,
} from "@/lib/ai-styles";
import { useCurrentMonth } from "@/lib/use-current-month";
import { BgmSelect } from "../bgm-select";
import { CategoryPicker } from "@/components/category-picker";
import { createInvitation } from "../actions";

// AI 초대장 만들기 — 3단계 마법사 (앱 99_Template/AI.모바일 화면 시안과 동일 흐름)
// Step1 모임 종류·화풍 선택 → Step2 AI 인사말·일시·정원·장소 입력 →
// Step3 AI 시안 선택 → E2EE 초대장 생성. 생성 이미지는 R2 wslrun-images/ai/.

// 카테고리/화풍/이미지 매체는 @/lib/ai-styles 공유 카탈로그 사용 (ai-pool과 공용)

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
  "🧳 여행": ["japanese", "papercut", "render3d"],
  "📚 독서모임": ["line", "sketch", "papercut"],
  "💍 결혼식/청첩장": ["minimal", "japanese", "vintage"],
  "👶 돌잔치/회혼잔치": ["cute", "warm", "papercut"],
  "🎓 입학/졸업식": ["pop", "render3d", "modern"],
  "🎊 개업/기념식": ["modern", "pop", "vintage"],
  "💐 기념일 파티": ["dreamy", "warm", "japanese"],
  "✨ 기타": ["warm", "minimal", "japanese"],
};

// 카테고리/키워드에 맞춘 AI 추천 인사말 템플릿
const GREETING_TEMPLATES: Record<string, string[]> = {
  "🎄 크리스마스": [
    "올해도 함께할 수 있어 정말 기쁩니다. 트리 아래에서 소중한 분들과 잊지 못할 추억을 만들 수 있도록, 따뜻한 마음을 담아 초대합니다.",
    "눈 내리는 겨울밤, 따뜻한 공간에서 소중한 사람들과 함께하는 크리스마스가 되길 바랍니다. 맛있는 음식과 좋은 이야기로 마음까지 풍성해지는 시간이 될 거예요.",
    "함께 모여 웃고 이야기 나누는 것만으로도 특별한 크리스마스가 됩니다. 올 한 해도 고생 많으셨고, 새해에는 더 좋은 일만 가득하길 응원하며 초대합니다.",
  ],
  "🍻 팀 회식": [
    "올해도 수고 많으셨습니다. 팀원들과 편안한 자리에서 한 해의 피로를 풀고, 맛있는 음식과 함께하는 소중한 시간을 마련했으니 부담 없이 함께해 주세요.",
    "고된 일상 뒤에 찾아오는 회식은 언제나 반가운 소식이죠. 팀의 웃음과 좋은 대화가 오가는 즐거운 자리가 될 수 있도록 최선을 다해 준비했습니다.",
    "서로의 수고를 격려하고 좋은 기억을 나누는 시간이 필요한 때입니다. 이번 회식에서 팀원들과 더 가까워지는 즐거운 시간을 보내요.",
  ],
  "🥂 연말 파티": [
    "한 해를 마무리하는 특별한 파티에 초대합니다. 떠나는 해의 감사를 담고, 다가올 새해의 설렘을 함께 나눌 수 있는 자리를 준비했어요.",
    "올해도 정말 고생 많으셨습니다. 잊지 못할 추억을 만들 수 있도록 화려하고 즐거운 파티를 준비했으니, 함께해 주시면 감사하겠습니다.",
    "한 해의 끝자락에서 모이는 특별한 밤입니다. 올해의 성과를 자랑하고 새해의 포부를 나누며, 잊지 못할 시간을 만들어봐요.",
  ],
  "🎂 생일 축하": [
    "생일을 진심으로 축하합니다! 평소에 고마웠던 마음을 전하고, 소중한 분들과 함께 기쁨을 나누고 싶어 이 자리를 마련했습니다.",
    "특별한 날을 함께 축하해 줄 소중한 분들을 초대합니다. 케이크 자르고 소원 빌 시간, 웃음과 축하로 가득 채워봐요.",
    "생일은 한 해에 한 번뿐인 특별한 날입니다. 여러분과 함께라면 더 특별하고 행복한 하루가 될 거예요. 함께 축하해 주세요!",
  ],
  "🏃 동호회 모임": [
    "좋아하는 것을 함께 나누는 모임에 초대합니다. 같은 취향을 가진 분들과 편하게 이야기 나누고, 함께하는 즐거움을 만끽해요.",
    "함께 운동하고 이야기 나눌 즐거운 시간입니다. 실력보다 함께하는 마음이 더 중요하니, 부담 없이 참여해 주세요.",
    "취미를 공유하는 소중한 시간이에요. 새로운 인연을 만들고, 함께 성장하는 즐거운 모임이 될 거라 기대됩니다.",
  ],
  "🍱 소풍/피크닉": [
    "잔디 위에서 맛있는 음식과 웃음 가득한 소풍이에요. 도시의 소음을 벗어나 특별한 하루를 함께 보내고 싶습니다.",
    "맑은 날씨 아래 함께하는 피크닉에 초대합니다. 좋아하는 음식을 나눠 먹고, 좋은 추억을 만들 수 있는 시간이 될 거예요.",
    "도시를 벗어나 자연 속에서 보내는 특별한 하루입니다. 함께 떠나서 편안하고 즐거운 시간을 만들어봐요.",
  ],
  "⛺ 캠핑": [
    "별이 쏟아지는 밤, 모닥불 앞에서 소중한 추억을 만들어요. 자연 속에서 함께하는 캠핑의 즐거움을 나누고 싶습니다.",
    "숲속에서 보내는 특별한 캠핑에 초대합니다. 텐트에서 하룻밤을 보내며 자연과 교감하는 특별한 경험을 함께해요.",
    "일상의 스트레스를 잊고 자연 속에서 재충전할 수 있는 시간이 될 거예요. 함께 캠핑하며 특별한 추억을 만들어봐요.",
  ],
  "🥾 등산/트레킹": [
    "함께 정상까지 오르는 즐거운 시간이 될 거예요. 좋은 공기와 멋진 전망을 함께 누리며, 서로 격려하며 올라가요.",
    "좋은 공기와 멋진 전망, 함께 누려요. 걷는 것 자체가 즐거움이 되는 산행 모임에 초대합니다.",
    "함께 걷는 즐거움, 산행 모임에 초대합니다. 초보자도 환영하니, 건강한 몸과 마음으로 함께해 주세요.",
  ],
  "🎬 영화 감상": [
    "좋은 영화와 좋은 사람들, 함께 관람 모임에 초대합니다. 스크린 앞에서 즐거운 시간을 보내고, 감상 후 이야기 나누는 자리예요.",
    "함께 감상하고 이야기 나누는 영화의 밤이에요. 같은 작품을 보며 각자의 감상을 나누는 특별한 시간이 될 거예요.",
    "좋은 영화는 좋은 사람들과 함께 볼 때 더 즐겁습니다. 함께 관람하고, 영화에 대한 생각을 나누는 모임에 초대합니다.",
  ],
  "🎲 보드게임": [
    "보드게임 한 판 어때요? 함께 웃고 경쟁하는 재미있는 시간에 초대합니다. 게임을 좋아하는 분들이라면 누구나 환영해요.",
    "함께 웃고 경쟁하는 재미있는 시간이에요. 다양한 보드게임을 준비했으니, 게임의 밤을 함께 즐겨요.",
    "게임으로 시작되는 즐거운 모임에 초대합니다. 승부욕과 우정이 공존하는 특별한 시간, 함께해요.",
  ],
  "☕ 브런치/카페": [
    "맛있는 브런치와 좋은 대화, 여유로운 시간을 함께해요. 느긋한 오후에 맛있는 음식을 나누며 소중한 시간을 보내요.",
    "따뜻한 카페에서 소중한 분들과 여유를 즐겨요. 맛있는 디저트와 커피로 시작되는 편안한 모임입니다.",
    "느긋한 오후, 맛있는 음식과 함께해요. 바쁜 일상에서 잠시 벗어나 여유로운 시간을 함께 나누고 싶습니다.",
  ],
  "⚽ 운동/스포츠": [
    "함께 땀 흘리고 즐기는 스포츠 모임에 초대합니다. 팀워크가 빛나는 즐거운 시간, 함께해요.",
    "함께 운동하며 보내는 활기찬 시간이에요. 건강도 챙기고, 즐거움도 나누는 운동 모임입니다.",
    "운동의 즐거움과 건강의 혜택을 함께 누려요. 초보자도 환영하니 부담 없이 함께해 주세요.",
  ],
  "🎨 전시회/공연": [
    "좋은 작품과 공연을 함께 감상하는 시간을 마련했어요. 예술과 문화의 즐거움을 함께 나누고 싶은 분들을 초대합니다.",
    "예술과 문화의 즐거움, 함께 나눠요. 감성적인 시간을 함께할 분들과 특별한 경험을 만들고 싶습니다.",
    "좋은 공연과 전시를 함께 즐기는 시간이에요. 문화의 향기를 함께 맡으며, 예술적 감성을 공유해요.",
  ],
  "🏖️ 당일치기": [
    "도시를 벗어나 당일치기 여행, 함께 떠나요. 가까운 곳에서 특별한 하루를 보내며, 소중한 추억을 만들어요.",
    "가까운 곳에서 특별한 하루를 보내요. 여행의 설렘을 하루 만에 느낄 수 있는 당일치기 모임입니다.",
    "함께 떠나는 짧고 즐거운 여행에 초대합니다. 바쁜 일상에서 잠시 벗어나, 특별한 하루를 함께 만들어요.",
  ],
  "🧳 여행": [
    "좋은 곳에서 좋은 사람들과 함께하는 여행, 함께 떠나요. 새로운 풍경과 이야기가 가득한 시간이 될 거예요.",
    "함께 계획하고 함께 떠나는 여행에 초대합니다. 맛있는 음식과 멋진 풍경, 좋은 추억을 함께 만들어요.",
    "여행의 설렘을 나눌 수 있도록 자리를 마련했습니다. 즐거운 동행과 특별한 순간들을 기대하고 있어요.",
  ],
  "📚 독서모임": [
    "좋은 책과 깊은 대화, 독서모임에 초대합니다. 함께 읽고 나누는 지적인 시간이 될 거예요.",
    "함께 읽고 나누는 지적인 시간이 될 거예요. 책 이야기로 시작되는 따뜻한 모임이에요.",
    "책 이야기로 시작되는 따뜻한 모임이에요. 다양한 책을 함께 읽고, 깊이 있는 대화를 나누는 시간이 될 거예요.",
  ],
  "💍 결혼식/청첩장": [
    "저희의 새로운 시작을 함께 축복해 주시면 감사하겠습니다. 두 사람이 서로를 아끼며 평생 함께하겠다는 서약의 자리에, 소중한 분들을 모시고 싶습니다.",
    "평생을 함께하겠다는 약속의 날입니다. 축복과 덕담을 나눌 수 있도록, 가장 소중한 분들을 자리에 모십니다.",
    "새로운 부부의 출발을 함께 기뻐해 주시면 감사하겠습니다. 두 사람이 서로에게 더 빛나는 사람이 되길 바라는 마음을 담아 초대합니다.",
  ],
  "👶 돌잔치/회혼잔치": [
    "아기의 첫 생일을 가족과 함께 축하하는 자리를 마련했습니다. 건강하게 자라온 우리 아이의 소중한 순간을 함께 나눠주세요.",
    "소중한 분들의 축복이 가득하길 바랍니다. 우리 가족의 기쁜 날을 함께 축하해 주시면 감사하겠습니다.",
    "가족의 기쁜 날을 함께 나누고 싶어 자리를 마련했습니다. 따뜻한 축복과 덕담을 들려주시면 큰 힘이 됩니다.",
  ],
  "🎓 입학/졸업식": [
    "새로운 시작을 축하합니다! 앞으로의 여정이 더 빛나길 바라며, 소중한 분들과 함께 기쁜 순간을 나누고 싶습니다.",
    "졸업과 입학, 새로운 장을 여는 특별한 날입니다. 축하와 응원을 나눌 수 있도록 함께해 주세요.",
    "학업의 결실을 함께 축하하는 자리입니다. 앞으로의 도약을 응원하며, 기쁜 순간을 함께 나누고 싶습니다.",
  ],
  "🎊 개업/기념식": [
    "새로운 출발을 축하하는 자리를 마련했습니다. 여러분의 성원과 축복이 큰 힘이 되리라 믿습니다. 많은 관심 부탁드립니다.",
    "기념할 만한 성과를 함께 축하하고 싶어 자리를 마련했습니다. 따뜻한 축하와 응원을 들려주세요.",
    "함께 성장해 온 시간에 감사하며, 새로운 출발을 축하하는 자리에 초대합니다. 많은 성원 부탁드립니다.",
  ],
  "💐 기념일 파티": [
    "함께한 세월을 기념하는 특별한 밤입니다. 서로에게 고마웠던 마음을 전하고, 앞으로의 행복을 함께 약속하는 자리에 초대합니다.",
    "잊지 못할 추억을 만든 우리의 기념일을 함께 축하해 주세요. 사랑과 행복이 가득한 자리가 될 수 있도록 준비했습니다.",
    "서로에게 전하고 싶었던 마음을 담아 기념일 파티를 준비했습니다. 함께 웃고 이야기 나누며 특별한 시간을 만들어봐요.",
  ],
  "✨ 기타": [
    "소중한 분들과 함께하는 소중한 시간, 이 자리에 초대합니다. 편안한 마음으로 함께해 주세요.",
    "좋은 사람들과 함께하는 즐거운 모임에 초대합니다. 부담 없이 참여해 따뜻한 시간을 나눠요.",
    "함께 모여 이야기 나누고 즐거운 시간을 보낼 수 있도록 자리를 마련했습니다. 많은 관심 부탁드립니다.",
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
// 정성초대(create-wizard)과 동일한 필드 라벨 스타일 — 입력 패턴 통일
const label = "mb-1 block text-sm font-medium";

interface GalleryItem {
  name: string;
  url: string;
}

export function AiStudio() {
  const month = useCurrentMonth();
  const [step, setStep] = useState(0);
  const [category, setCategory] = useState(() => orderedCategories(month)[0]);
  const [style, setStyle] = useState<string>("warm");
  const [imageStyle, setImageStyle] = useState<string>("illustration");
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
  const [postEvent, setPostEvent] = useState("keep");
  // BGM 자동 추천 — 카테고리+키워드로 선택, 사용자가 직접 바꾸면 자동 해제
  const bgmAuto = useRef(true);
  const [description, setDescription] = useState(greetingList(orderedCategories(month)[0], "")[0]);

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
  // 미리보기를 확인 단계 시안으로 시드했는지 — 최초 1회만
  const previewSeeded = useRef(false);
  // 안내 메시지 자동 입력 추적 — 기본 문구/이전 AI값일 때만 덮어씀 (사용자 수정 보존)
  const initialDesc = useRef(description);
  const descAuto = useRef("");
  const descRef = useRef(description);
  // 사용자가 안내 메시지를 직접 수정했는지 — true면 AI 자동 입력 차단 (수정 내용 보존)
  const descTouched = useRef(false);

  useEffect(() => {
    previewKeyRef.current = `${category}|${style}|${imageStyle}`;
  }, [category, style, imageStyle]);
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
          imageStyle,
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
      fd.set("post_event_action", postEvent);
      fd.set("ai_image_url", candidates[selected]);
      if (responsePubkey) fd.set("response_pubkey", responsePubkey);

      await createInvitation(fd);
    });
  }

  const selectedUrl =
    selected >= 0 && selected < candidates.length ? candidates[selected] : null;

  // 테마+화풍에 맞는 AI 일러스트 미리보기 — 버튼 클릭 시에만 생성, 조합별 캐시
  function generatePreview(force = false) {
    const key = `${category}|${style}|${imageStyle}`;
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
        imageStyle,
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
          setPreviewImage(previewImages.current[`${category}|${value}|${imageStyle}`] ?? null);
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
        {["모임", "정보", "확인"].map((label, i) => (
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
          {/* 선택 칩 + 탭하면 전체 카테고리 모달 — 상시 공간 절약 */}
          <div className="mb-4">
            <CategoryPicker
              categories={orderedCategories(month)}
              selected={category}
              onSelect={(cat) => {
                setCategory(cat);
                // 테마 변경 시 미리보기는 해당 조합의 캐시 이미지로 교체
                setPreviewImage(previewImages.current[`${cat}|${style}|${imageStyle}`] ?? null);
              }}
            />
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
          {/* 이미지 매체 — 일러스트 / 실사 사진 */}
          <p className="mb-1.5 mt-3 text-sm font-bold text-neutral-700 dark:text-neutral-300">
            🖼️ 이미지 스타일
          </p>
          <div className="mb-1 flex gap-2">
            {IMAGE_STYLES.map((s) => (
              <button
                key={s.value}
                type="button"
                onClick={() => {
                  setImageStyle(s.value);
                  setPreviewImage(
                    previewImages.current[`${category}|${style}|${s.value}`] ?? null,
                  );
                }}
                className={`shrink-0 whitespace-nowrap rounded-md border px-3 py-1.5 text-xs ${
                  imageStyle === s.value
                    ? "border-yellow-500 bg-yellow-50 font-bold text-neutral-900 dark:bg-yellow-950/40 dark:text-neutral-100"
                    : "border-neutral-200 text-neutral-600 dark:border-neutral-700 dark:text-neutral-300"
                }`}
              >
                {s.label}
              </button>
            ))}
          </div>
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
                alt="AI 이미지 미리보기"
                className="mt-3 h-40 w-full rounded-lg object-cover"
              />
              <p className="mt-1 text-xs text-neutral-400">
                ✨ 테마+화풍에 맞게 AI가 생성한 이미지입니다. 실제 초대장
                시안은 다음 단계에서 만듭니다.
              </p>
            </>
          )}
          {!previewImage && previewLoading && (
            <div className="mt-3 flex h-40 w-full items-center justify-center rounded-lg border border-neutral-200 text-xs text-neutral-400 dark:border-neutral-800">
              AI 이미지 생성 중…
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
              ? "AI 이미지 생성 중…"
              : previewImage
                ? "AI 이미지 다시 생성"
                : "AI 이미지 미리보기"}
          </button>
        </div>
      )}

      {step === 1 && (
        <div className="rounded-md border border-neutral-200 p-3 dark:border-neutral-800">
          <div className="flex flex-col gap-2">
            <div>
              <label className={label}>모임 이름 *</label>
              <input
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder="토요일 저녁 BBQ"
                maxLength={60}
                className={input}
              />
            </div>
            <div>
              <label className={label}>일시 *</label>
              <input
                type="datetime-local"
                value={eventAt}
                onChange={(e) => setEventAt(e.target.value)}
                className={input}
                aria-label="일시"
              />
            </div>
            <div>
              <label className={label}>정원 *</label>
              <input
                value={capacity}
                onChange={(e) => setCapacity(e.target.value)}
                placeholder="20"
                inputMode="numeric"
                className={input}
              />
            </div>
            <div>
              <label className={label}>장소</label>
              <input
                value={placeName}
                onChange={(e) => setPlaceName(e.target.value)}
                placeholder="강남역 근처 OO"
                className={input}
              />
            </div>
            <div>
              <label className={label}>주소</label>
              <input
                value={placeAddress}
                onChange={(e) => setPlaceAddress(e.target.value)}
                placeholder="서울 강남구 ..."
                className={input}
              />
              <p className="mt-1 text-xs text-neutral-500">
                입력한 주소는 카카오지도와 자동링크 됩니다
              </p>
            </div>
            <div>
              <label className={label}>홈페이지 링크</label>
              <input
                value={placeUrl}
                onChange={(e) => setPlaceUrl(e.target.value)}
                type="url"
                placeholder="https://example.com"
                className={input}
              />
            </div>
            <div>
              <label className={label}>배경음악 (선택)</label>
              <BgmSelect
                value={bgm}
                onChange={(v) => {
                  bgmAuto.current = false;
                  setBgm(v);
                }}
                className={input}
              />
              <p className="mt-1 text-xs text-neutral-500">
                초대장 페이지에서 방문자가 재생할 수 있는 음악입니다. 듣기로 미리 들어볼 수 있습니다.
              </p>
            </div>
            <div>
              <label className={label}>모임 종료 후</label>
              <select
                value={postEvent}
                onChange={(e) => setPostEvent(e.target.value)}
                className={input}
              >
                <option value="keep">유지 — 그대로 보관</option>
                <option value="hide">비공개 — 링크 잠금</option>
                <option value="delete7">자동 삭제 — 종료 후 7일 뒤</option>
                <option value="delete30">자동 삭제 — 종료 후 30일 뒤</option>
              </select>
              <p className="mt-1 text-xs text-neutral-500">
                모임이 끝난 뒤 초대장을 어떻게 처리할지 선택합니다.
              </p>
            </div>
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
              // 테마 단계 미리보기 이미지를 확인 단계 시안으로 자동 시드 (최초 1회)
              if (
                step === 1 &&
                !previewSeeded.current &&
                previewImage &&
                !candidates.includes(previewImage)
              ) {
                previewSeeded.current = true;
                const next = [...candidates, previewImage];
                setCandidates(next);
                setSelected(next.length - 1);
              }
              setStep((s) => s + 1);
            }}
            className="flex-1 rounded-md bg-yellow-400 py-2.5 text-sm font-bold text-neutral-900 disabled:opacity-50"
          >
            {step === 0 ? "다음: 정보" : "AI 생성하기"}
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
