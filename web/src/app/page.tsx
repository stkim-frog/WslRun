import { SampleCarousel } from "./sample-carousel";

// 폐쇄형 전환 — 공개 "다가오는 모임" 섹션 삭제 (REQ-035).
// 홈은 브랜드 히어로 + 샘플 캐러셀만 표시.
export const instant = false;

export default function Home() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-2 pt-6 pb-10">
      {/* 히어로 — 앱 홈 탭과 동일 카피 */}
      <header className="mb-6 text-center">
        <p className="text-[15px] font-extrabold tracking-[0.2em] text-neutral-900 dark:text-neutral-100">
          안심 모바일 초대장
        </p>
        <h1 className="mt-6 text-[26px] font-extrabold leading-snug text-neutral-900 dark:text-neutral-100">
          오프라인 모임의 첫 시작,
          <br />
          아름다운 초대장을 만들어 보세요
        </h1>
        <p className="mt-2 text-xs leading-relaxed text-neutral-500">
          누구나 초대장을 만들 수 있고,
          <br />
          카카오톡으로 간편하게 공유할 수 있습니다.
        </p>
      </header>

      <SampleCarousel />
    </main>
  );
}
