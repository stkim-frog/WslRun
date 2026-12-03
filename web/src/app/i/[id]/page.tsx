import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { createServiceClient } from "@/lib/supabase";
import { findInvitationByRef } from "@/lib/slug";
import { RespondForm } from "./respond-form";
import { ShareButton } from "./share-button";
import { AdminPanel } from "./admin-panel";
import { EventCountdown } from "./countdown";
import { PlacePhoto } from "./place-photo";

// 초대장 데이터는 요청 시점에 DB에서 읽는 동적 라우트 — 블로킹 렌더 허용
export const instant = false;

export async function generateMetadata({
  params,
}: PageProps<"/i/[id]">): Promise<Metadata> {
  const { id } = await params;
  const supabase = createServiceClient();
  const inv = await findInvitationByRef(supabase, id);
  if (!inv) return { title: "초대장" };

  const canonicalId = inv.slug ?? inv.id;

  const when = new Date(inv.event_at).toLocaleString("ko-KR", {
    month: "long",
    day: "numeric",
    weekday: "short",
    hour: "numeric",
    minute: "2-digit",
  });
  const title = `${inv.title} — 초대장`;
  const description = [
    when,
    inv.place_name,
    inv.description ? `안내: ${inv.description}` : null,
    inv.place_url ? `홈페이지: ${inv.place_url}` : null,
  ]
    .filter(Boolean)
    .join(" · ");

  // 카카오는 og:url을 canonical로 사용 — www는 스크랩 실패하므로 apex로 통일
  const siteUrl = (process.env.NEXT_PUBLIC_SITE_URL ?? "").replace(
    "://www.",
    "://",
  );
  const image = inv.place_image_url
    ? {
        // 카카오 OG 실험: Supabase 직접 URL (프록시 경유 시 이미지 fetch 실패 의심)
        url: inv.place_image_url,
        alt: inv.title,
      }
    : {
        // 기본 이미지는 Supabase Storage 직접 URL — www 도메인은 카카오 이미지 fetch 실패
        url: `${process.env.NEXT_PUBLIC_SUPABASE_URL}/storage/v1/object/public/place-images/og-default.png`,
        width: 1200,
        height: 630,
        alt: inv.title,
      };

  return {
    title,
    description,
    openGraph: {
      type: "website",
      siteName: "오프라인 초대장",
      title,
      description,
      url: `${siteUrl}/i/${encodeURI(canonicalId)}`,
      images: [image],
    },
    twitter: {
      card: "summary_large_image",
      title,
      description,
      images: [image.url],
    },
  };
}

export default async function InvitationPage({
  params,
  searchParams,
}: PageProps<"/i/[id]">) {
  const { id } = await params;
  const { t, ref } = await searchParams;
  const supabase = createServiceClient();

  const invitation = await findInvitationByRef(supabase, id);
  if (!invitation) notFound();

  let invitedVia: string | null = null;
  if (typeof ref === "string" && ref.length <= 80 && ref !== "") {
    try {
      invitedVia = decodeURIComponent(ref);
    } catch {
      invitedVia = ref;
    }
  }

  const [{ data: responses }, { data: candidates }] = await Promise.all([
    supabase
      .from("response")
      .select("guest_name,status")
      .eq("invitation_id", invitation.id),
    supabase
      .from("invitation")
      .select("id,slug,title,event_at,place_name,place_image_url")
      .neq("id", invitation.id)
      .gte(
        "event_at",
        // eslint-disable-next-line react-hooks/purity -- 서버 컴포넌트 데이터 조회용 현재 시각
        new Date(Date.now() - 7 * 86400000).toISOString(),
      )
      .order("event_at", { ascending: true })
      .limit(50),
  ]);
  const counts = { attend: 0, decline: 0, maybe: 0 };
  for (const r of responses ?? []) {
    counts[r.status as keyof typeof counts] += 1;
  }
  const remaining = Math.max(0, invitation.capacity - counts.attend);
  const isFull = counts.attend >= invitation.capacity;
  const isAdmin = typeof t === "string" && t === invitation.admin_token;

  // 관련 모임 추천 — 같은 장소 우선, 이후 일시 가까운 순 최대 3건
  const related = (candidates ?? [])
    .map((c) => {
      const samePlace =
        invitation.place_name &&
        c.place_name &&
        c.place_name.trim().toLowerCase() ===
          invitation.place_name.trim().toLowerCase();
      const diffDays = Math.abs(
        new Date(c.event_at).getTime() - new Date(invitation.event_at).getTime(),
      ) / 86400000;
      return { ...c, score: (samePlace ? 1000 : 0) - diffDays };
    })
    .sort((a, b) => b.score - a.score)
    .slice(0, 3);

  // 재참여 멤버 — 이 초대장 응답자 중 다른 모임에도 참석한 사람
  const guestNames = [
    ...new Set(
      (responses ?? [])
        .map((r) => r.guest_name as string | null)
        .filter((n): n is string => !!n && n.trim() !== ""),
    ),
  ];
  const repeatCounts = new Map<string, number>();
  if (guestNames.length > 0) {
    const { data: allMine } = await supabase
      .from("response")
      .select("guest_name,invitation_id")
      .eq("status", "attend")
      .in("guest_name", guestNames);
    const seen = new Map<string, Set<string>>();
    for (const r of allMine ?? []) {
      const name = r.guest_name as string;
      const set = seen.get(name) ?? new Set<string>();
      set.add(r.invitation_id as string);
      seen.set(name, set);
    }
    for (const [name, set] of seen) {
      if (set.size > 1) repeatCounts.set(name, set.size);
    }
  }

  const when = new Date(
    new Date(invitation.event_at).toLocaleString("en-US", {
      timeZone: "Asia/Seoul",
    })
  );
  const weekday = ["일", "월", "화", "수", "목", "금", "토"][when.getDay()];
  const hh = String(when.getHours()).padStart(2, "0");
  const mm = String(when.getMinutes()).padStart(2, "0");
  const dateStr = `${when.getFullYear()}. ${when.getMonth() + 1}. ${when.getDate()} (${weekday}) ${hh}:${mm}`;

  const mapUrl =
    invitation.place_lat != null && invitation.place_lng != null
      ? `https://map.kakao.com/link/map/${encodeURIComponent(invitation.place_name ?? "장소")},${invitation.place_lat},${invitation.place_lng}`
      : invitation.place_address
        ? `https://map.kakao.com/?q=${encodeURIComponent(invitation.place_address)}`
        : null;

  const publicId = invitation.slug ?? invitation.id;
  // 카카오 스크랩 호환 — www/쿼리/프래그먼트는 OG 스크랩 실패 → apex + /r/ 경로로 유입 추적
  const shareBase = (process.env.NEXT_PUBLIC_SITE_URL ?? "").replace(
    "://www.",
    "://",
  );
  const shareUrl = `${shareBase}/i/${encodeURI(publicId)}/r/${encodeURIComponent(publicId)}`;
  const ogImageUrl = invitation.place_image_url ?? null;

  // E2EE 장소 사진 — 암호문은 private 버킷이라 서명 URL을 발급해 클라이언트에 전달.
  // 키는 URL fragment(#k=)에만 존재 — 서버는 암호문 URL만 알고 내용을 모름.
  let encImageUrl: string | null = null;
  const encPath = invitation.place_image_enc_path ?? null;
  if (encPath) {
    const { data: signed } = await supabase.storage
      .from("place-images-enc")
      .createSignedUrl(encPath, 60 * 60);
    encImageUrl = signed?.signedUrl ?? null;
  }

  return (
    <main className="mx-auto flex min-h-dvh w-full max-w-md flex-col px-2 pt-3 pb-6">
      {/* 오픈런 카운트다운 — 로고 위 */}
      <EventCountdown eventAt={invitation.event_at} />
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img
        src="/thinkthenrun-logo.svg"
        alt="ThinkThenRun"
        className="-mx-2 mb-2 w-[calc(100%+1rem)] h-auto self-start"
      />
      <PlacePhoto
        encUrl={encImageUrl}
        previewUrl={invitation.place_image_url}
        storageKey={publicId}
        alt={invitation.place_name ?? invitation.title}
        className="mb-3 aspect-[16/9] w-full rounded-lg object-cover"
      />

      <div className="flex items-start justify-between gap-2">
        <h1 className="text-2xl font-bold leading-tight">{invitation.title}</h1>
        {isFull && (
          <span className="shrink-0 rounded-full bg-red-100 px-2 py-1 text-xs font-bold text-red-600 dark:bg-red-950 dark:text-red-300">
            정원 마감
          </span>
        )}
      </div>

      {invitation.description && (
        <div className="mt-3">
          <p className="text-[13px] font-bold text-neutral-500">안내</p>
          <p className="mt-1 whitespace-pre-wrap text-[15px] leading-relaxed">
            {invitation.description}
          </p>
        </div>
      )}

      <ul className="mt-4 space-y-2 text-[15px]">
        <li className="flex gap-1.5">
          <span className="shrink-0">ㆍ</span>
          <span>
            일시: <span className="font-medium">{dateStr}</span>
          </span>
        </li>
        {invitation.place_name && (
          <li className="flex gap-1.5">
            <span className="shrink-0">ㆍ</span>
            <span>
              장소:{" "}
              {mapUrl ? (
                <a
                  href={mapUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="font-medium text-blue-600 underline"
                >
                  {invitation.place_name}
                </a>
              ) : (
                <span className="font-medium">{invitation.place_name}</span>
              )}
            </span>
          </li>
        )}
        {invitation.place_address && (
          <li className="flex gap-1.5">
            <span className="shrink-0">ㆍ</span>
            <span className="text-neutral-600 dark:text-neutral-400">
              주소: {invitation.place_address}
            </span>
          </li>
        )}
        <li className="flex gap-1.5">
          <span className="shrink-0">ㆍ</span>
          <span>
            정원: 선착순 {invitation.capacity}석
            <span className="text-neutral-500">
              {" "}
              (현재 남은 자리: {remaining}석)
            </span>
          </span>
        </li>
      </ul>

      {/* 음식점 홈페이지 링크 버튼 */}
      {invitation.place_url && (
        <a
          href={invitation.place_url}
          target="_blank"
          rel="noopener noreferrer"
          className="mt-3 flex items-center justify-center gap-2 rounded-md bg-neutral-800 py-3 font-bold text-white active:bg-neutral-700 dark:bg-neutral-200 dark:text-neutral-900 dark:active:bg-neutral-300"
        >
          <span aria-hidden>🔗</span>
          홈페이지 바로가기
        </a>
      )}

      {/* 정원 현황 */}
      <section className="mt-4 rounded-lg border border-neutral-200 p-3 dark:border-neutral-700">
        <div className="flex items-baseline justify-between text-sm">
          <span className="text-neutral-500">참석 현황</span>
          <span className="font-bold">
            {counts.attend}/{invitation.capacity}명
            <span className="ml-1 text-xs font-normal text-neutral-500">
              (남은 자리 {remaining}명)
            </span>
          </span>
        </div>
        <div className="mt-2 h-2 w-full overflow-hidden rounded-full bg-neutral-200 dark:bg-neutral-700">
          <div
            className="h-full bg-yellow-400 transition-all"
            style={{ width: `${Math.min(100, (counts.attend / invitation.capacity) * 100)}%` }}
          />
        </div>
        <p className="mt-1 text-xs text-neutral-500">
          참석 {counts.attend} · 미정 {counts.maybe} · 불참 {counts.decline}
        </p>
        {repeatCounts.size > 0 && (
          <p className="mt-1 text-xs text-neutral-500">
            재참여 멤버:{" "}
            {[...repeatCounts.entries()]
              .sort((a, b) => b[1] - a[1])
              .map(([name, n]) => `${name}(${n}회)`)
              .join(", ")}
          </p>
        )}
      </section>

      {/* 참석 응답 */}
      <RespondForm
        invitationId={publicId}
        disabled={isFull}
        defaultName=""
        invitedVia={invitedVia}
      />

      {/* 카카오 공유 */}
      <div className="mt-3">
        <ShareButton
          invitationId={publicId}
          title={invitation.title}
          description={[
            `${dateStr}${invitation.place_name ? ` · ${invitation.place_name}` : ""}`,
            invitation.description ? `안내: ${invitation.description}` : "",
          ]
            .filter(Boolean)
            .join("\n")}
          imageUrl={ogImageUrl}
          shareUrl={shareUrl}
        />
      </div>

      {/* 관련 모임 추천 */}
      {related.length > 0 && (
        <section className="mt-6">
          <h2 className="text-sm font-bold text-neutral-500">이런 모임도 있어요</h2>
          <ul className="mt-2 space-y-2">
            {related.map((r) => {
              const rId = r.slug ?? r.id;
              const rWhen = new Date(r.event_at).toLocaleString("ko-KR", {
                month: "long",
                day: "numeric",
                weekday: "short",
                hour: "numeric",
                minute: "2-digit",
              });
              return (
                <li key={r.id}>
                  <a
                    href={`/i/${encodeURI(rId)}/r/${encodeURIComponent(publicId)}`}
                    className="flex items-center gap-3 rounded-lg border border-neutral-200 p-2.5 active:bg-neutral-50 dark:border-neutral-700 dark:active:bg-neutral-800"
                  >
                    {r.place_image_url ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img
                        src={r.place_image_url}
                        alt=""
                        className="h-12 w-12 shrink-0 rounded-md object-cover"
                      />
                    ) : (
                      <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-md bg-yellow-100 text-lg dark:bg-yellow-900/40">
                        🏃
                      </div>
                    )}
                    <div className="min-w-0">
                      <p className="truncate text-sm font-bold">{r.title}</p>
                      <p className="truncate text-xs text-neutral-500">
                        {rWhen}
                        {r.place_name ? ` · ${r.place_name}` : ""}
                      </p>
                    </div>
                  </a>
                </li>
              );
            })}
          </ul>
        </section>
      )}

      {isAdmin && (
        <AdminPanel
          invitationId={publicId}
          adminToken={invitation.admin_token}
          title={invitation.title}
          eventAt={invitation.event_at}
          capacity={invitation.capacity}
          isFull={isFull}
          // eslint-disable-next-line react-hooks/purity -- 서버 컴포넌트에서 현재 시각 비교
          isPast={new Date(invitation.event_at).getTime() < Date.now()}
        />
      )}
    </main>
  );
}
