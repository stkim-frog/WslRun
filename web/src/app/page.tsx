import Link from "next/link";
import { createServiceClient } from "@/lib/supabase";
import { SAMPLE_INVITATIONS } from "@/lib/samples";
import { SampleGallery, type SampleCard } from "./sample-gallery";

// 앱 홈 화면(99.Template 11/12 시안)과 동일한 글래스 카드 구성.
// AI 히어로 카드 → /ai, 직접 만들기 → /create, 보관함 목록 → /list.
// 배경 그라데이션/부유 애니메이션은 globals.css의 home-* 키프레임 사용.
export const instant = false;

const INK = "#3C1E1E";
const SUB = "#8A8A8E";

function LockIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" aria-hidden>
      <rect x="5" y="11" width="14" height="9" rx="2" stroke={INK} strokeWidth="2" />
      <path d="M8 11V7a4 4 0 0 1 8 0v4" stroke={INK} strokeWidth="2" />
    </svg>
  );
}

function SparklesIcon() {
  return (
    <svg width="30" height="30" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path
        d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9L12 3z"
        fill={INK}
      />
      <path
        d="M19 15l.9 2.1L22 18l-2.1.9L19 21l-.9-2.1L16 18l2.1-.9L19 15z"
        fill={INK}
        opacity="0.7"
      />
      <path
        d="M5 15l.7 1.8L7.5 17.5l-1.8.7L5 20l-.7-1.8L2.5 17.5l1.8-.7L5 15z"
        fill={INK}
        opacity="0.7"
      />
    </svg>
  );
}

function EnvelopeIcon() {
  return (
    <svg width="68" height="68" viewBox="0 0 24 24" fill="none" aria-hidden>
      <rect x="3" y="5" width="18" height="14" rx="3" stroke="white" strokeWidth="1.8" />
      <path d="M4 7l8 6 8-6" stroke="white" strokeWidth="1.8" strokeLinecap="round" />
    </svg>
  );
}

function CardStackIcon() {
  return (
    <svg width="76" height="66" viewBox="0 0 48 42" fill="none" aria-hidden>
      <rect x="16" y="4" width="26" height="24" rx="5" fill="white" opacity="0.35" transform="rotate(8 29 16)" />
      <rect x="10" y="8" width="26" height="24" rx="5" fill="white" opacity="0.55" transform="rotate(4 23 20)" />
      <rect x="6" y="12" width="26" height="24" rx="5" fill="white" opacity="0.8" />
      <rect x="11" y="18" width="16" height="3" rx="1.5" fill="white" opacity="0.9" />
      <rect x="11" y="24" width="10" height="3" rx="1.5" fill="white" opacity="0.7" />
    </svg>
  );
}

function ShieldIcon() {
  return (
    <svg width="26" height="26" viewBox="0 0 24 24" fill="none" aria-hidden>
      <path
        d="M12 3l7 3v5c0 4.5-3 8.5-7 10-4-1.5-7-5.5-7-10V6l7-3z"
        fill={INK}
        opacity="0.85"
      />
      <path d="M9 12l2 2 4-4" stroke="#FEE500" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

export default async function Home() {
  // 테마별 샘플 초대장 — 샘플 레코드를 조회해 카드 데이터 구성.
  // 샘플이 없거나 조회 실패 시 섹션 자체를 숨긴다.
  let samples: SampleCard[] = [];
  try {
    const supabase = createServiceClient();
    const slugs = SAMPLE_INVITATIONS.map((s) => s.slug);
    const { data } = await supabase
      .from("invitation")
      .select("slug,title,event_at,place_name,place_image_url")
      .in("slug", slugs);
    const bySlug = new Map((data ?? []).map((r) => [r.slug as string, r]));
    samples = SAMPLE_INVITATIONS.map((ref) => {
      const r = bySlug.get(ref.slug);
      return {
        slug: ref.slug,
        category: ref.category,
        kind: ref.kind,
        title: (r?.title as string) ?? "",
        eventAt: (r?.event_at as string) ?? "",
        placeName: (r?.place_name as string | null) ?? null,
        imageUrl: (r?.place_image_url as string | null) ?? null,
      };
    }).filter((s) => s.title !== "");
  } catch {
    samples = [];
  }

  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col bg-[#F7F7F9] px-5 pt-4 pb-5">
      {/* 상단 인사말 + E2EE 배지 */}
      <header className="flex items-center justify-between pt-3">
        <p className="text-lg font-medium" style={{ color: SUB }}>
          반가워요 👋
        </p>
        <span
          className="flex items-center gap-1 rounded-full px-2.5 py-1"
          style={{ background: "rgba(254,229,0,0.28)" }}
        >
          <LockIcon />
          <span className="text-[11px] font-bold" style={{ color: INK }}>
            E2EE 암호화
          </span>
        </span>
      </header>

      {/* AI 히어로 카드 → /ai */}
      <Link
        href="/ai"
        className="home-ai-gradient relative mt-5 block h-[220px] overflow-hidden rounded-[26px] p-6 shadow-[0_10px_22px_rgba(245,124,0,0.3)] transition-transform active:scale-[0.98]"
        style={{
          backgroundImage:
            "linear-gradient(120deg, #FEE500 0%, #FFB300 50%, #FF8A50 100%)",
        }}
      >
        {/* 3D 오브 그래픽 — 우상단 부유 */}
        <div className="home-float absolute -right-1.5 top-1 pointer-events-none">
          <div
            className="flex h-[74px] w-[74px] items-center justify-center rounded-full border"
            style={{
              background:
                "radial-gradient(circle at 30% 30%, rgba(255,255,255,0.85), rgba(255,243,196,0.55) 45%, rgba(255,183,77,0.3))",
              borderColor: "rgba(255,255,255,0.75)",
              boxShadow: "0 0 16px rgba(255,152,0,0.4)",
            }}
          >
            <SparklesIcon />
          </div>
        </div>

        <div className="relative">
          <span
            className="inline-block rounded-xl px-2.5 py-1 text-[11px] font-bold"
            style={{ background: "rgba(60,30,30,0.1)", color: INK }}
          >
            ✨ AI 스마트 추천
          </span>
          <h2
            className="mt-3 text-[22px] font-extrabold tracking-tight"
            style={{ color: INK }}
          >
            감성초대장
          </h2>
          <p className="mt-1.5 text-[13.5px] font-medium" style={{ color: "rgba(60,30,30,0.75)" }}>
            문구와 디자인을 한 번에 추천받아요
          </p>
          <div
            className="mt-4 rounded-2xl border px-3.5 py-2.5 text-[12.5px] font-semibold leading-snug"
            style={{
              background: "rgba(255,255,255,0.4)",
              borderColor: "rgba(255,255,255,0.6)",
              color: INK,
              whiteSpace: "pre-line",
            }}
          >
            AI가 그려주는 감성 초대장,{"\n"}우리끼리만 열리는 비밀의 방
          </div>
        </div>
      </Link>

      {/* 한줄초대장 — 한 줄 입력 → AI가 초대장 작성 */}
      <Link
        href="/oneline"
        className="relative mt-3.5 flex items-center gap-3 overflow-hidden rounded-[22px] p-4 text-white shadow-[0_8px_18px_rgba(124,77,255,0.28)] transition-transform active:scale-[0.98]"
        style={{
          backgroundImage:
            "linear-gradient(120deg, #7C4DFF 0%, #536DFE 55%, #40C4FF 100%)",
        }}
      >
        <div className="min-w-0 flex-1">
          <p className="text-[15px] font-extrabold">✨ 한줄초대장</p>
          <p className="mt-0.5 text-[12px] font-medium text-white/80">
            한 줄만 적으면 AI가 초대장 완성
          </p>
        </div>
        <span className="shrink-0 rounded-full bg-white/20 px-3 py-1.5 text-[11px] font-bold">
          시작하기 →
        </span>
      </Link>

      {/* 하단 2분할 — 직접 만들기 / 보관함 목록 */}
      <div className="mt-3.5 flex items-start gap-3.5">
        <div className="flex flex-1 flex-col">
        <Link
          href="/create"
          className="relative flex h-[165px] flex-col justify-between overflow-hidden rounded-[26px] p-4 text-white shadow-[0_10px_22px_rgba(239,108,0,0.3)] transition-transform active:scale-[0.98]"
          style={{
            backgroundImage: "linear-gradient(135deg, #EF6C00 0%, #E65100 100%)",
          }}
        >
          <div>
            <p className="text-lg font-extrabold">정성초대장</p>
            <p className="mt-1 whitespace-pre-line text-[12.5px] font-medium text-white/70">
              AI추천 실사사진{"\n"}내사진첨부
            </p>
          </div>
          <div className="home-float pointer-events-none absolute bottom-3 right-3">
            <EnvelopeIcon />
          </div>
        </Link>
        {/* Pixabay 실사 사진 AI 자동 추천 — 직접 만들기 기능 셀링 포인트 */}
        <div className="mt-2 flex w-full items-center gap-1.5 rounded-xl border border-neutral-200 bg-white px-2.5 py-1.5 shadow-sm">
          <span className="text-[12px] leading-none">✨</span>
          <span className="text-[11px] font-bold leading-snug" style={{ color: INK }}>
            AI가 Pixabay 사진 자동 추천
          </span>
        </div>
        </div>

        <div className="flex flex-1 flex-col">
        <Link
          href="/list"
          className="relative flex h-[165px] flex-col justify-between overflow-hidden rounded-[26px] p-4 text-white shadow-[0_10px_22px_rgba(143,90,29,0.3)] transition-transform active:scale-[0.98]"
          style={{
            backgroundImage: "linear-gradient(135deg, #D9A21B 0%, #8F5A1D 100%)",
          }}
        >
          <div>
            <p className="text-lg font-extrabold">초대장목록</p>
            <p className="mt-1 text-[12.5px] font-medium text-white/70">
              만든 카드 보기
            </p>
            <p className="mt-1 text-[12.5px] font-bold text-yellow-200">
              공지사항 카톡전송
            </p>
          </div>
          <div className="home-float-alt pointer-events-none absolute bottom-3 right-3">
            <CardStackIcon />
          </div>
        </Link>
        {/* 누가 참석 하지? — 문구만 표시 (기능 추가 예정) */}
        <div className="mt-2 rounded-[18px] border border-neutral-200 bg-white px-3.5 py-3 text-[12px] font-extrabold shadow-sm" style={{ color: INK }}>
          누가 참석 하지?
        </div>
        </div>
      </div>

      {/* AI 이미지 풀 → /ai-pool */}
      <Link
        href="/ai-pool"
        className="mt-3.5 flex items-center gap-3 rounded-[22px] border border-neutral-200 bg-white px-4 py-3.5 shadow-sm transition-transform active:scale-[0.98]"
      >
        <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-yellow-50 text-lg">
          🖼️
        </span>
        <span className="min-w-0">
          <span className="block text-[14px] font-extrabold" style={{ color: INK }}>
            AI 이미지 풀
          </span>
          <span className="mt-0.5 block truncate text-[11.5px] font-medium" style={{ color: SUB }}>
            카테고리·화풍·스타일별 AI 생성 이미지 모아보기
          </span>
        </span>
        <span className="ml-auto shrink-0 text-neutral-300">›</span>
      </Link>

      {/* 테마별 샘플 초대장 갤러리 */}
      <SampleGallery samples={samples} />

      {/* E2EE 보안 글래스 배너 */}
      <div
        className="mt-4.5 flex items-center gap-3.5 rounded-[22px] border p-4"
        style={{
          background: "linear-gradient(135deg, rgba(255,255,255,0.95), rgba(255,248,225,0.9))",
          borderColor: "#E8E8EC",
          boxShadow: "0 8px 20px rgba(230,214,0,0.15)",
        }}
      >
        <div
          className="flex h-[52px] w-[52px] shrink-0 items-center justify-center rounded-2xl border"
          style={{
            background: "linear-gradient(135deg, #FFF9C4, #FFF59D)",
            borderColor: "#fff",
          }}
        >
          <ShieldIcon />
        </div>
        <div>
          <p className="text-[15px] font-extrabold text-neutral-900">소중한 내 사진</p>
          <p className="mt-0.5 text-[12px] font-medium leading-snug" style={{ color: SUB }}>
            카카오톡으로 간편하게 공유하세요.{"\n"}
            E2EE 기술로 서버관리자도 볼 수 없어요.{"\n"}
            안전하게 보호됩니다.
          </p>
        </div>
      </div>

      {/* 개인정보/저작권 안내 진입 */}
      <div className="mt-4 text-center">
        <Link
          href="/privacy"
          className="text-xs text-neutral-500 underline-offset-2 hover:underline"
        >
          [AI 모임 초대방] 개인정보 보호 및 저작권 안내
        </Link>
      </div>
    </main>
  );
}
