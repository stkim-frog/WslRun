import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { createServiceClient, type Invitation } from "@/lib/supabase";
import { RespondForm } from "./respond-form";
import { ShareButton } from "./share-button";
import { AdminPanel } from "./admin-panel";

// 초대장 데이터는 요청 시점에 DB에서 읽는 동적 라우트 — 블로킹 렌더 허용
export const instant = false;

export async function generateMetadata({
  params,
}: PageProps<"/i/[id]">): Promise<Metadata> {
  const { id } = await params;
  const supabase = createServiceClient();
  const { data } = await supabase
    .from("invitation")
    .select("title, description, place_name, event_at, place_image_url")
    .eq("id", id)
    .single();

  const inv = data as Pick<
    Invitation,
    "title" | "description" | "place_name" | "event_at" | "place_image_url"
  > | null;
  if (!inv) return { title: "초대장" };

  const when = new Date(inv.event_at).toLocaleString("ko-KR", {
    month: "long",
    day: "numeric",
    weekday: "short",
    hour: "numeric",
    minute: "2-digit",
  });
  const title = `${inv.title} — 초대장`;
  const description = [when, inv.place_name, inv.description]
    .filter(Boolean)
    .join(" · ");

  const siteUrl = process.env.NEXT_PUBLIC_SITE_URL ?? "";
  const image = inv.place_image_url
    ? { url: inv.place_image_url, alt: inv.title }
    : {
        url: `${siteUrl}/og-default.png`,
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
      url: `${siteUrl}/i/${id}`,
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
  const { t } = await searchParams;
  const supabase = createServiceClient();

  const { data: inv } = await supabase
    .from("invitation")
    .select("*")
    .eq("id", id)
    .single();
  if (!inv) notFound();

  const { data: responses } = await supabase
    .from("response")
    .select("status")
    .eq("invitation_id", id);

  const invitation = inv as Invitation;
  const counts = { attend: 0, decline: 0, maybe: 0 };
  for (const r of responses ?? []) {
    counts[r.status as keyof typeof counts] += 1;
  }
  const remaining = Math.max(0, invitation.capacity - counts.attend);
  const isFull = counts.attend >= invitation.capacity;
  const isAdmin = typeof t === "string" && t === invitation.admin_token;

  const when = new Date(invitation.event_at);
  const dateStr = when.toLocaleString("ko-KR", {
    year: "numeric",
    month: "long",
    day: "numeric",
    weekday: "long",
    hour: "numeric",
    minute: "2-digit",
  });

  const mapUrl =
    invitation.place_lat != null && invitation.place_lng != null
      ? `https://map.kakao.com/link/map/${encodeURIComponent(invitation.place_name ?? "장소")},${invitation.place_lat},${invitation.place_lng}`
      : invitation.place_address
        ? `https://map.kakao.com/?q=${encodeURIComponent(invitation.place_address)}`
        : null;

  const shareUrl = `${process.env.NEXT_PUBLIC_SITE_URL ?? ""}/i/${invitation.id}`;

  return (
    <main className="mx-auto flex min-h-dvh w-full max-w-md flex-col px-2 pt-4 pb-6">
      {invitation.place_image_url && (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={invitation.place_image_url}
          alt={invitation.place_name ?? invitation.title}
          className="mb-3 aspect-[16/9] w-full rounded-lg object-cover"
        />
      )}

      <div className="flex items-start justify-between gap-2">
        <h1 className="text-2xl font-bold leading-tight">{invitation.title}</h1>
        {isFull && (
          <span className="shrink-0 rounded-full bg-red-100 px-2 py-1 text-xs font-bold text-red-600 dark:bg-red-950 dark:text-red-300">
            정원 마감
          </span>
        )}
      </div>

      <dl className="mt-3 space-y-1 text-sm">
        <div className="flex gap-2">
          <dt className="w-12 shrink-0 text-neutral-500">일시</dt>
          <dd className="font-medium">{dateStr}</dd>
        </div>
        {invitation.place_name && (
          <div className="flex gap-2">
            <dt className="w-12 shrink-0 text-neutral-500">장소</dt>
            <dd>
              {mapUrl ? (
                <a href={mapUrl} target="_blank" rel="noopener noreferrer" className="font-medium text-blue-600 underline">
                  {invitation.place_name}
                </a>
              ) : (
                <span className="font-medium">{invitation.place_name}</span>
              )}
            </dd>
          </div>
        )}
        {invitation.place_address && (
          <div className="flex gap-2">
            <dt className="w-12 shrink-0 text-neutral-500">주소</dt>
            <dd className="text-neutral-600 dark:text-neutral-400">{invitation.place_address}</dd>
          </div>
        )}
      </dl>

      {invitation.description && (
        <p className="mt-3 whitespace-pre-wrap rounded-lg bg-neutral-100 p-3 text-sm dark:bg-neutral-800">
          {invitation.description}
        </p>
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
      </section>

      {/* 참석 응답 */}
      <RespondForm
        invitationId={invitation.id}
        disabled={isFull}
        defaultName=""
      />

      {/* 카카오 공유 */}
      <div className="mt-3">
        <ShareButton
          invitationId={invitation.id}
          title={invitation.title}
          description={`${dateStr}${invitation.place_name ? ` · ${invitation.place_name}` : ""}`}
          imageUrl={invitation.place_image_url}
          shareUrl={shareUrl}
        />
      </div>

      {isAdmin && (
        <AdminPanel invitationId={invitation.id} adminToken={invitation.admin_token} />
      )}
    </main>
  );
}
