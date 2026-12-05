import Link from "next/link";

import { SampleCarousel } from "./sample-carousel";

// 폐쇄형 전환 — 공개 "다가오는 모임" 섹션 삭제 (REQ-035).
// 홈은 브랜드 히어로 + 샘플 캐러셀만 표시.
export const instant = false;

export default function Home() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col px-2 pt-6 pb-10">
      {/* 히어로 — 앱 홈 탭과 동일 카피 */}
      <header className="mb-4 pt-8 text-center">
        <h1 className="text-[26px] font-extrabold leading-snug text-neutral-900 dark:text-neutral-100">
          오프라인 모임의 첫 시작,
          <br />
          아름다운 초대장을 만들어 보세요
        </h1>
        <p className="mt-7 pl-8 text-left text-[13px] leading-loose text-neutral-500">
          🖼️ 소중한 내 사진,
          <br />
          💬 카카오톡으로 간편하게 공유하세요.
          <br />
          🔐 [종단간 암호화 - E2EE] 기술로 서버관리자도 볼수 없어요.
          <br />
          🛡️ 안전하게 보호됩니다.
        </p>
        <p className="mt-4 text-xs leading-relaxed text-neutral-400 dark:text-neutral-500">
          무단 캡처·도용을 막아주는 자동 워터마크를 지원합니다
        </p>
      </header>

      <SampleCarousel />

      {/* 개인정보/저작권 안내 진입 — REQ-035 ⑧ */}
      <div className="mt-6 text-center">
        <Link
          href="/privacy"
          className="text-xs text-neutral-500 underline-offset-2 hover:underline"
        >
          [안심모바일초대장] 개인정보 보호 및 저작권 안내
        </Link>
      </div>
    </main>
  );
}
