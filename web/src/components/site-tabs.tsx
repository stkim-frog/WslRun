"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

const TABS = [
  { href: "/", label: "홈", match: (p: string) => p === "/" },
  { href: "/create", label: "만들기", match: (p: string) => p.startsWith("/create") },
  { href: "/list", label: "목록", match: (p: string) => p.startsWith("/list") },
];

export function SiteTabs() {
  const pathname = usePathname();
  return (
    <nav className="sticky top-0 z-10 border-b border-neutral-200 bg-white/90 backdrop-blur dark:border-neutral-800 dark:bg-neutral-950/90">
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
    </nav>
  );
}
