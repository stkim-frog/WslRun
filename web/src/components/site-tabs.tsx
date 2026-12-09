"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

const TABS = [
  { href: "/", label: "🏠 홈", match: (p: string) => p === "/" },
  { href: "/create", label: "📝 정성초대장", match: (p: string) => p.startsWith("/create") },
  { href: "/ai", label: "✨ 감성초대장", match: (p: string) => p.startsWith("/ai") },
  { href: "/list", label: "📋 초대장목록", match: (p: string) => p.startsWith("/list") },
];

// 모바일은 하단 고정 탭(앱과 동일), 데스크톱은 상단 sticky 탭.
// 레이아웃에서 데스크톱용은 children 앞, 모바일용은 children 뒤에 배치한다.
export function SiteTabs({ mobile = false }: { mobile?: boolean }) {
  const pathname = usePathname();
  const inner = (
    <div className="mx-auto flex w-full max-w-md">
      {TABS.map((tab) => {
        const active = tab.match(pathname);
        return (
          <Link
            key={tab.href}
            href={tab.href}
            className={`flex-1 py-3 text-center text-sm font-bold ${
              active
                ? "text-neutral-900 underline decoration-yellow-400 decoration-4 underline-offset-[-13px] dark:text-neutral-100"
                : "text-neutral-400 dark:text-neutral-500"
            }`}
          >
            {tab.label}
          </Link>
        );
      })}
    </div>
  );

  if (mobile) {
    return (
      <nav className="sticky bottom-0 z-10 border-t border-neutral-200 bg-white/90 pb-[env(safe-area-inset-bottom)] backdrop-blur dark:border-neutral-800 dark:bg-neutral-950/90 md:hidden">
        {inner}
      </nav>
    );
  }

  return (
    <nav className="sticky top-0 z-10 hidden border-b border-neutral-200 bg-white/90 backdrop-blur dark:border-neutral-800 dark:bg-neutral-950/90 md:block">
      {inner}
    </nav>
  );
}
