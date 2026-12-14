import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = {
  title: "앱 다운로드 — Gather",
  description:
    "Gather Android 앱 최신 버전 다운로드. 감성 초대장, 한줄카드, 재즈 연주를 만나보세요.",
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

export default function DownloadPage() {
  return (
    <main className="mx-auto flex min-h-dvh w-full max-w-md flex-1 flex-col bg-white dark:bg-neutral-900">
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
