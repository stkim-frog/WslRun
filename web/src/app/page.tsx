import { Suspense } from "react";
import Link from "next/link";
import { connection } from "next/server";
import { SampleCarousel } from "./sample-carousel";
import { createServiceClient } from "@/lib/supabase";

// 히어로/캐러셀은 정적 셸, 다가오는 모임만 요청 시점 DB 조회 (cacheComponents)
export const instant = false;

export default function Home() {
  return (
    <main className="mx-auto w-full max-w-md px-2 pt-6 pb-10">
      {/* 히어로 — 앱 홈 탭과 동일 카피 */}
      <header className="mb-6 text-center">
        <p className="text-[13px] font-extrabold tracking-[0.4em] text-neutral-900 dark:text-neutral-100">
          SLOWRUN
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

      {/* 다가오는 모임 — 앱 홈 탭과 동일 (최대 5건) */}
      <Suspense fallback={null}>
        <UpcomingMeetings />
      </Suspense>

      {/* 만들기 CTA — /create 폼으로 이동 */}
      <div className="sticky bottom-0 -mx-2 mt-8 bg-white/95 px-2 pt-2 pb-1 backdrop-blur dark:bg-neutral-950/95">
        <Link
          href="/create"
          className="block w-full rounded-md bg-yellow-400 py-3 text-center text-base font-bold text-neutral-900 active:bg-yellow-500"
        >
          초대장 만들기
        </Link>
      </div>
    </main>
  );
}

// 다가오는 모임 — event_at >= now 오름차순 최대 5건 (앱 홈 탭과 동일)
async function UpcomingMeetings() {
  await connection();
  const supabase = createServiceClient();
  const { data: upcoming } = await supabase
    .from("invitation")
    .select("id,slug,title,event_at,place_name,capacity,place_image_url")
    .gte("event_at", new Date().toISOString())
    .order("event_at", { ascending: true })
    .limit(5);
  if (!upcoming || upcoming.length === 0) return null;

  return (
    <section className="mt-8">
      <div className="mb-3 flex items-baseline gap-2">
        <h2 className="text-[17px] font-bold text-neutral-900 dark:text-neutral-100">
          다가오는 모임
        </h2>
        <span className="text-xs text-neutral-400">{upcoming.length}</span>
      </div>
      <ul className="space-y-3">
        {upcoming.map((inv) => (
          <li key={inv.id as string}>
            <a
              href={`/i/${encodeURIComponent((inv.slug ?? inv.id) as string)}`}
              className="flex items-center gap-3 rounded-2xl border border-neutral-200 bg-white p-3 dark:border-neutral-700 dark:bg-neutral-900"
            >
              {inv.place_image_url ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img
                  src={inv.place_image_url as string}
                  alt=""
                  className="h-16 w-16 shrink-0 rounded-xl object-cover"
                />
              ) : (
                <div className="flex h-16 w-16 shrink-0 items-center justify-center rounded-xl bg-yellow-100 text-2xl dark:bg-yellow-900/40">
                  🏃
                </div>
              )}
              <div className="min-w-0 flex-1">
                <p className="truncate text-[15px] font-bold text-neutral-900 dark:text-neutral-100">
                  {inv.title as string}
                </p>
                <p className="mt-0.5 truncate text-xs text-neutral-500">
                  {formatEventAt(inv.event_at as string)}
                  {inv.place_name ? ` · ${inv.place_name as string}` : ""}
                  {inv.capacity ? ` · 정원 ${inv.capacity}석` : ""}
                </p>
              </div>
              <span className="shrink-0 text-xs text-neutral-400">›</span>
            </a>
          </li>
        ))}
      </ul>
    </section>
  );
}

// '2026. 12. 6 (일) 19:00' — 앱 formatEventAt과 동일 포맷
function formatEventAt(iso: string): string {
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return "";
  const weekdays = ["일", "월", "화", "수", "목", "금", "토"];
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${dt.getFullYear()}. ${dt.getMonth() + 1}. ${dt.getDate()} (${weekdays[dt.getDay()]}) ${pad(dt.getHours())}:${pad(dt.getMinutes())}`;
}
