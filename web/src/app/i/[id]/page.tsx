import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { createServiceClient } from "@/lib/supabase";
import { findInvitationByRef } from "@/lib/slug";
import { RespondForm } from "./respond-form";
import { ShareButton } from "./share-button";
import { NoticeSection } from "./notice-section";
import { AdminPanel } from "./admin-panel";
import { EventCountdown } from "./countdown";
import { PlacePhoto } from "./place-photo";
import { VisitRecorder } from "./visit-recorder";
import { BgmPlayer } from "./bgm-player";
import { BGM_TRACKS, bgmUrl } from "@/lib/bgm";
import { r2PublicUrl } from "@/lib/r2";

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
  const title = `[AI 모임 초대방] ${inv.title} — 초대장`;
  const description = [
    when,
    inv.place_name,
    inv.description ? `안내: ${inv.description}` : null,
    inv.place_url ? `홈페이지: ${inv.place_url}` : null,
    "우리끼리만 열리는 암호화 공간",
  ]
    .filter(Boolean)
    .join(" · ");

  // 카카오는 og:url을 canonical로 사용 — www는 스크랩 실패하므로 apex로 통일
  const siteUrl = (process.env.NEXT_PUBLIC_SITE_URL ?? "").replace(
    "://www.",
    "://",
  );
  // Private(E2EE) 이미지는 OG/카톡에 일러스트만 — 픽셀화 미리보기는
  // "미리보기 허용" 공유 시에만 사용 (REQ-035 카톡 2단계)
  const isPrivateImage = !!inv.place_image_enc_path;
  // OG 이미지 버전 쿼리 — 이미지 교체 시 v를 올려 카카오 캐시 무력화
  const ogDefault = "https://img.thinkthenrun.com/og-default.png?v=5";
  const image = isPrivateImage
    ? {
        url: ogDefault,
        width: 1200,
        height: 630,
        alt: "비공개 사진이 포함된 초대장",
      }
    : inv.place_image_url
      ? {
          // 카카오 OG 실험: Supabase 직접 URL (프록시 경유 시 이미지 fetch 실패 의심)
          url: inv.place_image_url,
          alt: inv.title,
        }
      : {
          // 기본 이미지는 Supabase Storage 직접 URL — www 도메인은 카카오 이미지 fetch 실패
          url: ogDefault,
          width: 1200,
          height: 630,
          alt: inv.title,
        };

  return {
    title,
    description,
    openGraph: {
      type: "website",
      siteName: "AI 모임 초대방",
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

  const { data: responses } = await supabase
    .from("response")
    .select("guest_name,status,ciphertext,rsvp_status,created_at")
    .eq("invitation_id", invitation.id);
  const counts = { attend: 0, decline: 0, maybe: 0 };
  for (const r of responses ?? []) {
    // 신규 E2EE 응답은 rsvp_status, 레거시 평문 응답은 status
    const st = (r.rsvp_status ?? r.status) as keyof typeof counts | null;
    if (st && st in counts) counts[st] += 1;
  }
  const remaining = Math.max(0, invitation.capacity - counts.attend);
  const isFull = counts.attend >= invitation.capacity;
  const isAdmin = typeof t === "string" && t === invitation.admin_token;

  const when = new Date(
    new Date(invitation.event_at).toLocaleString("en-US", {
      timeZone: "Asia/Seoul",
    })
  );
  const weekday = ["일", "월", "화", "수", "목", "금", "토"][when.getDay()];
  const hh = String(when.getHours()).padStart(2, "0");
  const mm = String(when.getMinutes()).padStart(2, "0");
  const dateStr = `${when.getFullYear()}. ${when.getMonth() + 1}. ${when.getDate()} (${weekday}) ${hh}:${mm}`;

  // 카카오맵 링크 우선순위: 좌표 핀 → 장소명 검색 → 주소 검색 → 직접 검색 안내
  const mapUrl =
    invitation.place_lat != null && invitation.place_lng != null
      ? `https://map.kakao.com/link/map/${encodeURIComponent(invitation.place_name ?? "장소")},${invitation.place_lat},${invitation.place_lng}`
      : invitation.place_name
        ? `https://map.kakao.com/?q=${encodeURIComponent(invitation.place_name)}`
        : invitation.place_address
          ? `https://map.kakao.com/?q=${encodeURIComponent(invitation.place_address)}`
          : null;

  const publicId = invitation.slug ?? invitation.id;
  const isLocked = invitation.locked === true;

  // 링크 잠금 — 비관리자는 잠금 안내만 표시 (데이터는 보존, 관리자만 해제 가능)
  if (isLocked && !isAdmin) {
    return (
      <main className="mx-auto flex min-h-dvh w-full max-w-md flex-col items-center justify-center px-6 text-center">
        <VisitRecorder refId={publicId} title={invitation.title} isAdmin={false} />
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img
          src="/brand-logo.svg"
          alt="AI 모임 초대방"
          className="mb-8 w-40"
        />
        <p className="text-4xl mb-4">🔒</p>
        <h1 className="text-xl font-bold">이 초대장은 잠겨 있습니다</h1>
        <p className="mt-2 text-sm text-neutral-500">
          주최자가 링크를 일시 중지했습니다.
          <br />
          다시 열리면 이 링크로 확인할 수 있습니다.
        </p>
      </main>
    );
  }
  // 카카오 스크랩 호환 — www/쿼리/프래그먼트는 OG 스크랩 실패 → apex + /r/ 경로로 유입 추적
  const shareBase = (process.env.NEXT_PUBLIC_SITE_URL ?? "").replace(
    "://www.",
    "://",
  );
  const shareUrl = `${shareBase}/i/${encodeURI(publicId)}/r/${encodeURIComponent(publicId)}`;
  const ogImageUrl = invitation.place_image_url ?? null;

  // E2EE 장소 사진 — 암호문은 R2 공개 URL로 전달 (암호문이라 공개돼도 내용 노출 없음).
  // 키는 URL fragment(#k=)에만 존재 — 서버는 암호문 URL만 알고 내용을 모름.
  const encPath = invitation.place_image_enc_path ?? null;
  const encImageUrl = encPath
    ? encPath.startsWith("http")
      ? encPath
      : r2PublicUrl(encPath)
    : null;

  return (
    <main className="mx-auto flex min-h-dvh w-full max-w-md flex-col px-2 pt-3 pb-6">
      <VisitRecorder
        refId={publicId}
        title={invitation.title}
        isAdmin={isAdmin}
      />
      {/* 오픈런 카운트다운 */}
      <EventCountdown eventAt={invitation.event_at} />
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
              주소:{" "}
              <a
                href={`https://map.kakao.com/?q=${encodeURIComponent(invitation.place_address)}`}
                target="_blank"
                rel="noopener noreferrer"
                className="font-medium text-blue-600 underline"
              >
                {invitation.place_address}
              </a>
            </span>
          </li>
        )}
        {!(invitation.place_lat != null && invitation.place_lng != null) &&
          (invitation.place_name || invitation.place_address) && (
            <li className="flex gap-1.5">
              <span className="shrink-0">ㆍ</span>
              <span className="text-neutral-500">
                카카오맵에서 장소를 직접 검색해 주세요.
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

      {/* 공지사항 — 작성/수정/삭제는 주최자(isAdmin)만 */}
      <NoticeSection
        invitationRef={publicId}
        invitationTitle={invitation.title}
        isAdmin={isAdmin}
        adminToken={isAdmin ? invitation.admin_token : null}
        shareUrl={shareUrl}
        shareImageUrl={ogImageUrl}
      />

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
      </section>

      {/* 참석 응답 — 링크 잠금 시 숨김 (관리자는 하단 패널에서 해제) */}
      {!isLocked && (
        <RespondForm
          invitationId={publicId}
          disabled={isFull}
          defaultName=""
          invitedVia={invitedVia}
          responsePubkey={invitation.response_pubkey ?? null}
        />
      )}

      {/* 배경음악 — 초대장에 BGM이 설정된 경우만 표시 */}
      {bgmUrl(invitation.bgm) && (
        <div className="mt-3">
          <BgmPlayer
            src={bgmUrl(invitation.bgm)!}
            label={
              BGM_TRACKS.find((t) => t.id === invitation.bgm)?.label ?? "음악"
            }
          />
        </div>
      )}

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
          encImageUrl={encImageUrl}
          shareUrl={shareUrl}
        />
      </div>

      {isAdmin && (
        <AdminPanel
          invitationId={publicId}
          adminToken={invitation.admin_token}
          shareUrl={shareUrl}
          title={invitation.title}
          eventAt={invitation.event_at}
          capacity={invitation.capacity}
          isFull={isFull}
          responsePubkey={invitation.response_pubkey ?? null}
          locked={isLocked}
          placeName={invitation.place_name}
          placeImageUrl={invitation.place_image_url}
          description={invitation.description}
          responses={(responses ?? []).map((r) => ({
            guest_name: r.guest_name,
            status: r.status,
            ciphertext: r.ciphertext ?? null,
            rsvp_status: r.rsvp_status ?? null,
            created_at: r.created_at,
          }))}
          // eslint-disable-next-line react-hooks/purity -- 서버 컴포넌트에서 현재 시각 비교
          isPast={new Date(invitation.event_at).getTime() < Date.now()}
        />
      )}

      {/* 개인정보/저작권 안내 — REQ-035 ⑧ */}
      <p className="mt-8 text-center">
        <Link
          href="/privacy"
          className="text-xs text-neutral-400 underline underline-offset-2"
        >
          [AI 모임 초대방] 개인정보 보호 및 저작권 안내
        </Link>
      </p>
    </main>
  );
}
