import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = {
  title: "Gather 앱 다운로드 — 감성 모임 초대장 Android APK",
  description:
    "Gather Android 앱 최신 버전 무료 다운로드. AI 감성 초대장, 한줄카드 12종, 재즈 연주 100곡, E2EE 암호화 공간까지 — 모임을 만드는 앱.",
  alternates: { canonical: "https://thinkthenrun.com/download" },
};

const APK_BASE = "https://img.thinkthenrun.com/apk";

const DOWNLOADS = [
  {
    href: `${APK_BASE}/latest-arm64-v8a-release.apk`,
    title: "최신 버전 (권장)",
    desc: "대부분의 스마트폰 — arm64-v8a",
    version: "v192 · 1.0.14+140",
    size: "약 23MB",
  },
  {
    href: `${APK_BASE}/latest-armeabi-v7a-release.apk`,
    title: "구형 기기용",
    desc: "32비트 armeabi-v7a 지원 기기",
    version: "v192 · 1.0.14+140",
    size: "약 21MB",
  },
];

const FEATURES: [string, string, string][] = [
  ["🎨", "AI 감성 초대장", "카테고리와 분위기만 고르면 AI가 초대장 자동 생성. 실사 사진·AI 이미지·BGM 선택까지."],
  ["💌", "한줄카드 12종", "감사·축하·작별·생일·명절·사랑해요 등. AI 인사말 추천 + 실사 사진 후보 최대 72장."],
  ["🎷", "재즈 연주 100곡", "끊기지 않는 연속 재생, 다른 화면에서도 계속 들리는 미니 플레이어."],
  ["🔒", "E2EE 암호화", "초대장 응답과 사진은 종단간 암호화. 서버 관리자도 내용을 볼 수 없습니다."],
  ["📢", "공지사항·정원 관리", "공지 첨부, 정원 체크, 참석/불참석 응답 수집까지 한 곳에서."],
  ["💬", "카카오톡 공유", "만든 초대장·카드를 카카오톡으로 바로 전송. 인사말과 이미지가 함께 전달됩니다."],
];

const JSON_LD = {
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  name: "Gather",
  operatingSystem: "Android",
  applicationCategory: "LifestyleApplication",
  inLanguage: "ko",
  url: "https://thinkthenrun.com/download",
  downloadUrl: `${APK_BASE}/latest-arm64-v8a-release.apk`,
  offers: { "@type": "Offer", price: "0", priceCurrency: "KRW" },
  description:
    "AI가 그려주는 감성 모임 초대장, 한줄카드, 재즈 연주까지 — 우리끼리의 모임을 만드는 앱",
};

export default function DownloadPage() {
  return (
    <main className="mx-auto flex min-h-dvh w-full max-w-md flex-1 flex-col bg-white dark:bg-neutral-900">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(JSON_LD) }}
      />
      <header className="sticky top-0 z-10 flex h-14 items-center border-b border-neutral-200 bg-white px-4 dark:border-neutral-700 dark:bg-neutral-900">
        <Link
          href="/"
          aria-label="뒤로가기"
          className="mr-3 text-xl text-neutral-700 dark:text-neutral-200"
        >
          ←
        </Link>
        <h1 className="text-base font-semibold text-neutral-900 dark:text-neutral-100">
          앱 다운로드
        </h1>
      </header>

      <div className="flex-1 px-5 py-8">
        <div className="rounded-2xl bg-[#FEE500] p-6 text-center dark:bg-[#3a2f00]">
          <div className="text-4xl font-black text-[#3C1E1E] dark:text-[#FEE500]">
            Gather
          </div>
          <p className="mt-2 text-sm font-medium text-[#3C1E1E]/80 dark:text-[#FEE500]/80">
            AI가 그려주는 감성 모임 초대장과 한줄카드, 재즈 연주
          </p>
        </div>

        <div className="mt-6 space-y-3">
          {DOWNLOADS.map((d) => (
            <a
              key={d.href}
              href={d.href}
              download
              className="flex items-center justify-between rounded-2xl border border-neutral-200 bg-white p-4 transition-colors hover:border-[#FEE500] dark:border-neutral-700 dark:bg-neutral-800"
            >
              <div>
                <div className="text-[15px] font-bold text-neutral-900 dark:text-neutral-100">
                  {d.title}
                </div>
                <div className="mt-0.5 text-xs text-neutral-500 dark:text-neutral-400">
                  {d.desc} · {d.version} · {d.size}
                </div>
              </div>
              <span className="rounded-full bg-[#FEE500] px-4 py-2 text-sm font-bold text-[#3C1E1E]">
                다운로드
              </span>
            </a>
          ))}
        </div>

        {/* 기능 소개 — 검색 노출/이해도 향상용 본문 */}
        <section className="mt-8">
          <h2 className="text-[15px] font-bold text-neutral-900 dark:text-neutral-100">
            Gather는 이런 앱입니다
          </h2>
          <div className="mt-3 space-y-3">
            {FEATURES.map(([icon, title, desc]) => (
              <div
                key={title}
                className="rounded-2xl border border-neutral-200 p-4 dark:border-neutral-700"
              >
                <div className="text-[15px] font-bold text-neutral-900 dark:text-neutral-100">
                  {icon} {title}
                </div>
                <p className="mt-1 text-[13px] leading-relaxed text-neutral-600 dark:text-neutral-300">
                  {desc}
                </p>
              </div>
            ))}
          </div>
        </section>

        <div className="mt-6 rounded-2xl bg-neutral-50 p-4 text-xs leading-relaxed text-neutral-500 dark:bg-neutral-800 dark:text-neutral-400">
          <p className="font-semibold text-neutral-700 dark:text-neutral-200">
            설치 방법
          </p>
          <ol className="mt-2 list-decimal space-y-1 pl-4">
            <li>위 버튼으로 APK 파일을 다운로드합니다.</li>
            <li>
              다운로드 완료 후 파일을 탭하면 설치가 시작됩니다.
              <br />
              &quot;알 수 없는 출처&quot; 안내가 나오면 설정에서 이 브라우저의
              설치를 허용해주세요.
            </li>
            <li>설치 후 앱을 실행하면 바로 사용 가능합니다.</li>
          </ol>
          <p className="mt-3">
            Google Play 스토어 출시를 준비 중입니다. 지금은 APK 직접 설치만
            지원합니다.
          </p>
        </div>
      </div>
    </main>
  );
}
