"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createServiceClient } from "@/lib/supabase";
import { isAdminToken, isMasterToken } from "@/lib/admin-auth";
import { createUniqueSlug, findInvitationByRef } from "@/lib/slug";
import {
  WATERMARK_REF_HEIGHT,
  WATERMARK_REF_WIDTH,
} from "@/lib/watermark";
import { buildWatermarkSvg } from "@/lib/watermark-svg";
import { geocodePlace } from "@/lib/geocode";
import { BGM_TRACKS } from "@/lib/bgm";
import { r2PublicUrl, r2Put } from "@/lib/r2";
import {
  countAttendees,
  deleteNotice,
  insertNotice,
  listNotices,
  markNoticeRead,
  unmarkNoticeRead,
  updateNotice,
} from "@/lib/notices";

export interface ActionResult {
  ok: boolean;
  reason?: string;
  message?: string;
}

const IMAGE_EXT = /^(jpe?g|png|webp|gif|avif)$/i;
const IMAGE_MAX_DIM = 1600;
const IMAGE_QUALITY = 82;

// 긴 변 1600px, JPEG q82로 리사이즈 + 우하단 시그니처 워터마크(모임 이름) 합성.
// 디코딩 불가(HEIC 등)·폰트/합성 실패 시 원본 그대로 반환
async function resizeImage(
  file: File,
  title: string,
): Promise<{ data: Blob | ArrayBuffer | Uint8Array; contentType: string; ext: string }> {
  try {
    const sharp = (await import("sharp")).default;
    const resized = await sharp(Buffer.from(await file.arrayBuffer()))
      .rotate() // EXIF 방향 보정
      .resize({
        width: IMAGE_MAX_DIM,
        height: IMAGE_MAX_DIM,
        fit: "inside",
        withoutEnlargement: true,
      })
      .jpeg({ quality: IMAGE_QUALITY, mozjpeg: true })
      .toBuffer({ resolveWithObject: true });

    // 워터마크: 모임 이름이 포함된 SVG 오버레이(800x240)를 출력 크기에 맞춰 스케일 후 우하단 합성.
    // 높이 제약(오버레이 ≤ 이미지 높이의 50%)으로 파노라마 등 극단 비율 대응
    const { width, height } = resized.info;
    const scale = Math.min(
      width / WATERMARK_REF_WIDTH,
      (height / WATERMARK_REF_HEIGHT) * 0.5,
    );
    const overlayW = Math.round(WATERMARK_REF_WIDTH * scale);
    const overlayH = Math.round(WATERMARK_REF_HEIGHT * scale);
    const svg = await buildWatermarkSvg(title);
    const overlay = await sharp(Buffer.from(svg))
      .resize({ width: overlayW, height: overlayH, fit: "fill" })
      .png()
      .toBuffer();
    const buf = await sharp(resized.data)
      .composite([
        {
          input: overlay,
          left: width - overlayW,
          top: height - overlayH,
        },
      ])
      .jpeg({ quality: IMAGE_QUALITY, mozjpeg: true })
      .toBuffer();

    return { data: new Uint8Array(buf), contentType: "image/jpeg", ext: "jpg" };
  } catch {
    const fallbackExt = (file.type.split("/")[1] ?? "jpg").replace("jpeg", "jpg");
    return {
      data: file,
      contentType: file.type || "application/octet-stream",
      ext: fallbackExt,
    };
  }
}

// 장소 사진 업로드 공통 — R2에 저장 후 공개 URL 반환, 실패 시 error 코드
async function uploadPlaceImage(
  image: File,
  title: string,
): Promise<{ url: string | null; error?: string }> {
  const ext = image.name.split(".").pop() ?? "jpg";
  if (!IMAGE_EXT.test(ext)) return { url: null, error: "image_type" };
  if (image.size > 15 * 1024 * 1024) return { url: null, error: "image_size" };
  const { data: uploadData, contentType, ext: outExt } = await resizeImage(image, title);
  const path = `${crypto.randomUUID()}.${outExt}`;
  const ok = await r2Put(path, uploadData, contentType);
  if (!ok) return { url: null, error: "upload" };
  return { url: r2PublicUrl(path) };
}

export async function createInvitation(formData: FormData): Promise<void> {
  const supabase = createServiceClient();

  const title = String(formData.get("title") ?? "").trim();
  const eventAt = String(formData.get("event_at") ?? "");
  const capacity = Number(formData.get("capacity") ?? 0);
  if (!title || !eventAt || !Number.isInteger(capacity) || capacity <= 0) {
    redirect("/create?error=invalid");
  }

  // 장소 사진 — E2EE 경로(클라이언트 암호화 완료)가 우선, 없으면 File 업로드 폴백
  let placeImageUrl: string | null = null;
  let placeImageEncPath: string | null = null;
  const encPathField = String(formData.get("place_image_enc_path") ?? "").trim();
  const previewUrlField = String(formData.get("place_image_url") ?? "").trim();
  if (encPathField && previewUrlField) {
    placeImageUrl = previewUrlField;
    placeImageEncPath = encPathField;
  } else {
    const image = formData.get("image");
    if (image instanceof File && image.size > 0) {
      const { url, error } = await uploadPlaceImage(image, title);
      if (error) redirect(`/create?error=${error}`);
      placeImageUrl = url;
    } else {
      // AI 생성 이미지 — 파일 미선택 시에만 적용 (파일 업로드 우선)
      const aiUrl = String(formData.get("ai_image_url") ?? "").trim();
      if (aiUrl.startsWith("https://")) placeImageUrl = aiUrl;
    }
  }

  const slug = await createUniqueSlug(supabase);

  // 응답 E2EE 공개키 — 클라이언트(resp-key-field)에서 생성, private는 기기 로컬만
  const responsePubkey = String(formData.get("response_pubkey") ?? "").trim();
  const bgmId = String(formData.get("bgm") ?? "").trim();

  // 모임 종료 후 처리 — keep(기본) | hide(비공개) | delete7/delete30(자동 삭제+유예)
  const postEvent = String(formData.get("post_event_action") ?? "keep").trim();
  const eventDate = new Date(eventAt);
  const postEventFields: {
    post_event_action: string;
    delete_after?: string;
  } =
    postEvent === "hide"
      ? { post_event_action: "hide" }
      : postEvent === "delete7" || postEvent === "delete30"
        ? {
            post_event_action: "delete",
            delete_after: new Date(
              eventDate.getTime() +
                (postEvent === "delete30" ? 30 : 7) * 24 * 60 * 60 * 1000,
            ).toISOString(),
          }
        : { post_event_action: "keep" };

  const placeName = String(formData.get("place_name") ?? "").trim() || null;
  const placeAddress =
    String(formData.get("place_address") ?? "").trim() || null;
  // 주소/장소명을 좌표로 변환 — 카카오맵 핀 표시용 (실패 시 null)
  const geo = await geocodePlace(placeAddress, placeName);

  const insertPayload = {
    slug,
    title,
    description: String(formData.get("description") ?? "").trim() || null,
    event_at: new Date(eventAt).toISOString(),
    place_name: placeName,
    place_address: placeAddress,
    ...(geo ? { place_lat: geo.lat, place_lng: geo.lng } : {}),
    place_image_url: placeImageUrl,
    ...(placeImageEncPath ? { place_image_enc_path: placeImageEncPath } : {}),
    ...(responsePubkey ? { response_pubkey: responsePubkey } : {}),
    place_url: normalizeUrl(String(formData.get("place_url") ?? "")),
    capacity,
    // 배경음악 — 카탈로그에 있는 트랙 id만 허용
    ...(BGM_TRACKS.some((t) => t.id === bgmId)
      ? { bgm: bgmId }
      : {}),
    ...postEventFields,
  };

  let { data, error } = await supabase
    .from("invitation")
    .insert(insertPayload)
    .select("id, admin_token, slug")
    .single();

  // E2EE 마이그레이션 미적용 환경 폴백 — 암호문 컬럼 제외하고 재시도 (미리보기만 저장)
  if (error?.message?.includes("place_image_enc_path")) {
    const { place_image_enc_path: _omit, ...rest } = insertPayload;
    void _omit;
    ({ data, error } = await supabase
      .from("invitation")
      .insert(rest)
      .select("id, admin_token, slug")
      .single());
  }

  // 응답 E2EE 마이그레이션 미적용 환경 폴백 — response_pubkey 제외 재시도
  if (error?.message?.includes("response_pubkey")) {
    const { response_pubkey: _omit2, ...rest } = insertPayload;
    void _omit2;
    ({ data, error } = await supabase
      .from("invitation")
      .insert(rest)
      .select("id, admin_token, slug")
      .single());
  }

  // BGM 마이그레이션 미적용 환경 폴백 — bgm 제외 재시도
  if (error?.message?.includes("bgm")) {
    const { bgm: _omit3, ...rest } = insertPayload;
    void _omit3;
    ({ data, error } = await supabase
      .from("invitation")
      .insert(rest)
      .select("id, admin_token, slug")
      .single());
  }

  // 종료 후 처리 마이그레이션 미적용 환경 폴백 — post_event_action/delete_after 제외 재시도
  if (error?.message?.includes("post_event_action") || error?.message?.includes("delete_after")) {
    const {
      post_event_action: _omit4,
      delete_after: _omit5,
      ...rest
    } = insertPayload;
    void _omit4;
    void _omit5;
    ({ data, error } = await supabase
      .from("invitation")
      .insert(rest)
      .select("id, admin_token, slug")
      .single());
  }

  if (error || !data) {
    redirect("/create?error=create");
  }

  // Location 헤더에 한글이 raw로 들어가면 ERR_INVALID_CHAR — 인코딩 필요
  redirect(`/i/${encodeURIComponent(data.slug ?? data.id)}?t=${data.admin_token}`);
}

export async function submitResponse(
  invitationRef: string,
  guestName: string,
  status: "attend" | "decline" | "maybe",
  invitedVia?: string | null,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation) {
    return { ok: false, reason: "not_found" };
  }
  if (invitation.locked === true) {
    return { ok: false, reason: "locked" };
  }

  const via =
    typeof invitedVia === "string" && invitedVia.length <= 80
      ? invitedVia
      : null;

  const { data, error } = await supabase.rpc("respond_to_invitation_v2", {
    p_invitation: invitation.id,
    p_name: guestName,
    p_status: status,
    p_invited_via: via,
  });

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  const result = data as { ok: boolean; reason?: string };
  if (result.ok) {
    revalidatePath(`/i/${invitationRef}`);
    return { ok: true };
  }
  return { ok: false, reason: result.reason ?? "error" };
}

// E2EE 응답 제출 — ciphertext(별명+status 암호문) + rsvp_status 공개 플래그만 전송.
// 정원 체크는 RPC가 rsvp_status='attend' 카운트로 원자 처리.
export async function submitEncryptedResponse(
  invitationRef: string,
  ciphertext: string,
  rsvpStatus: "attend" | "decline" | "maybe",
  respondentKey: string,
  invitedVia?: string | null,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation) {
    return { ok: false, reason: "not_found" };
  }
  if (invitation.locked === true) {
    return { ok: false, reason: "locked" };
  }

  const via =
    typeof invitedVia === "string" && invitedVia.length <= 80
      ? invitedVia
      : null;

  const { data, error } = await supabase.rpc("respond_to_invitation_v3", {
    p_invitation: invitation.id,
    p_ciphertext: ciphertext,
    p_rsvp_status: rsvpStatus,
    p_respondent_key: respondentKey,
    p_invited_via: via,
  });

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  const result = data as { ok: boolean; reason?: string };
  if (result.ok) {
    revalidatePath(`/i/${invitationRef}`);
    return { ok: true };
  }
  return { ok: false, reason: result.reason ?? "error" };
}

// 관리자: 응답 암호화 공개키 등록 — 레거시 초대장(키 없는 기존 초대장)용.
// private key는 호출부(클라이언트)가 이미 localStorage에 저장한 상태여야 함.
export async function setResponsePubkey(
  invitationRef: string,
  adminToken: string,
  publicKeyB64: string,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }
  if (!/^[A-Za-z0-9_-]{80,100}$/.test(publicKeyB64)) {
    return { ok: false, reason: "invalid" };
  }

  const { error } = await supabase
    .from("invitation")
    .update({ response_pubkey: publicKeyB64 })
    .eq("id", invitation.id);

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  return { ok: true };
}

// 공유/링크 복사 클릭 기록 — 리스트 정렬(공유 수 우선)용 카운터
export async function trackShare(invitationRef: string): Promise<void> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation) return;
  await supabase.rpc("increment_share_count", {
    p_invitation: invitation.id,
  });
}

export async function resetResponses(
  invitationRef: string,
  adminToken: string,
): Promise<ActionResult> {
  const supabase = createServiceClient();

  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || invitation.admin_token !== adminToken) {
    return { ok: false, reason: "unauthorized" };
  }

  const { error } = await supabase
    .from("response")
    .delete()
    .eq("invitation_id", invitation.id);

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  return { ok: true };
}

// /list 관리자 모드 잠금해제용 — 마스터 키 일치 여부만 확인
export async function verifyAdminToken(token: string): Promise<ActionResult> {
  if (isMasterToken(token)) {
    return { ok: true };
  }
  return { ok: false, reason: "unauthorized" };
}

// 관리자: 초대장 내용 수정 — admin_token 검증 후 service_role로 UPDATE
export async function updateInvitation(
  invitationRef: string,
  adminToken: string,
  formData: FormData,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }

  const title = String(formData.get("title") ?? "").trim();
  const eventAt = String(formData.get("event_at") ?? "");
  const capacity = Number(formData.get("capacity") ?? 0);
  if (!title || !eventAt || !Number.isInteger(capacity) || capacity <= 0) {
    return { ok: false, reason: "invalid" };
  }

  // 장소 사진 — E2EE 경로 우선, File 업로드 폴백, 둘 다 없으면 기존 유지
  let placeImageUrl = invitation.place_image_url;
  let placeImageEncPath =
    (invitation as { place_image_enc_path?: string | null })
      .place_image_enc_path ?? null;
  const encPathField = String(formData.get("place_image_enc_path") ?? "").trim();
  const previewUrlField = String(formData.get("place_image_url") ?? "").trim();
  if (encPathField && previewUrlField) {
    placeImageUrl = previewUrlField;
    placeImageEncPath = encPathField;
  } else {
    const image = formData.get("image");
    if (image instanceof File && image.size > 0) {
      const { url, error } = await uploadPlaceImage(image, title);
      if (error) return { ok: false, reason: error };
      placeImageUrl = url;
      placeImageEncPath = null; // 공개 이미지는 암호문 경로 제거
    }
  }

  const placeName = String(formData.get("place_name") ?? "").trim() || null;
  const placeAddress =
    String(formData.get("place_address") ?? "").trim() || null;
  // 주소/장소명 변경 시 좌표 재지오코딩 — 카카오맵 핀 표시용
  const geo = await geocodePlace(placeAddress, placeName);

  const updatePayload = {
    title,
    description: String(formData.get("description") ?? "").trim() || null,
    event_at: new Date(eventAt).toISOString(),
    place_name: placeName,
    place_address: placeAddress,
    place_lat: geo?.lat ?? null,
    place_lng: geo?.lng ?? null,
    place_url: normalizeUrl(String(formData.get("place_url") ?? "")),
    place_image_url: placeImageUrl,
    place_image_enc_path: placeImageEncPath,
    capacity,
  };

  let { error } = await supabase
    .from("invitation")
    .update(updatePayload)
    .eq("id", invitation.id);

  // E2EE 마이그레이션 미적용 환경 폴백 — 컬럼이 없으면 해당 필드 제외하고 재시도
  if (error?.message?.includes("place_image_enc_path")) {
    const { place_image_enc_path: _omit, ...rest } = updatePayload;
    void _omit;
    ({ error } = await supabase
      .from("invitation")
      .update(rest)
      .eq("id", invitation.id));
  }

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  revalidatePath("/list");
  return { ok: true };
}

// 관리자: 장소 사진만 변경 — 상세 페이지 관리자 패널용.
// E2EE hidden 필드(미리보기 URL + 암호문 경로)가 오면 그대로 반영하고,
// File 업로드 폴백이면 서버에서 워터마크 후 공개 이미지로 저장한다.
export async function updateInvitationImage(
  invitationRef: string,
  adminToken: string,
  formData: FormData,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }

  let placeImageUrl = invitation.place_image_url;
  let placeImageEncPath =
    (invitation as { place_image_enc_path?: string | null })
      .place_image_enc_path ?? null;
  const encPathField = String(formData.get("place_image_enc_path") ?? "").trim();
  const previewUrlField = String(formData.get("place_image_url") ?? "").trim();
  let imageUpdated = false;

  if (encPathField && previewUrlField) {
    placeImageUrl = previewUrlField;
    placeImageEncPath = encPathField;
    imageUpdated = true;
  } else {
    const image = formData.get("image");
    if (image instanceof File && image.size > 0) {
      const { url, error } = await uploadPlaceImage(image, invitation.title);
      if (error) return { ok: false, reason: error };
      placeImageUrl = url;
      placeImageEncPath = null; // 공개 이미지 폴백은 암호문 경로 제거
      imageUpdated = true;
    }
  }

  if (!imageUpdated) {
    return { ok: false, reason: "no_image" };
  }

  const updatePayload = {
    place_image_url: placeImageUrl,
    place_image_enc_path: placeImageEncPath,
  };
  let { error } = await supabase
    .from("invitation")
    .update(updatePayload)
    .eq("id", invitation.id);

  // E2EE 마이그레이션 미적용 환경 폴백 — 암호문 컬럼이 없으면 미리보기만 갱신
  if (error?.message?.includes("place_image_enc_path")) {
    const { place_image_enc_path: _omit, ...rest } = updatePayload;
    void _omit;
    ({ error } = await supabase
      .from("invitation")
      .update(rest)
      .eq("id", invitation.id));
  }

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  revalidatePath("/list");
  revalidatePath("/");
  return { ok: true };
}

// 관리자: 모임 일시만 변경 (마감된 초대장 재설정용)
export async function rescheduleInvitation(
  invitationRef: string,
  adminToken: string,
  eventAtIso: string,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }
  const eventAt = new Date(eventAtIso);
  if (Number.isNaN(eventAt.getTime())) {
    return { ok: false, reason: "invalid" };
  }

  const { error } = await supabase
    .from("invitation")
    .update({ event_at: eventAt.toISOString() })
    .eq("id", invitation.id);

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  revalidatePath("/list");
  return { ok: true };
}

// 관리자: 정원 추가 (정원 마감 시) — 기존 정원에 increment만큼 증가
export async function addInvitationCapacity(
  invitationRef: string,
  adminToken: string,
  increment: number,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }
  if (!Number.isInteger(increment) || increment <= 0 || increment > 100) {
    return { ok: false, reason: "invalid" };
  }

  const { error } = await supabase
    .from("invitation")
    .update({ capacity: invitation.capacity + increment })
    .eq("id", invitation.id);

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  revalidatePath("/list");
  return { ok: true };
}

export interface RegistryListItem {
  ref: string;
  id: string;
  title: string;
  description: string | null;
  eventAt: string;
  placeName: string | null;
  placeAddress: string | null;
  placeUrl: string | null;
  imageUrl: string | null;
  capacity: number;
  shareCount: number;
  attendCount: number;
  locked: boolean;
  noticeCount: number;
  latestNotice: string | null;
}

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// 폐쇄형 목록 — 기기 로컬 레지스트리의 ref들만 조회 (공개 목록 API 대체, REQ-035)
// 삭제된 초대장은 결과에서 빠지며 호출부에서 레지스트리를 정리한다.
export async function getRegistryInvitations(
  refs: string[],
): Promise<RegistryListItem[]> {
  const clean = [...new Set(refs.map((r) => r.trim()).filter(Boolean))].slice(
    0,
    100,
  );
  if (clean.length === 0) return [];

  const supabase = createServiceClient();
  const cols =
    "id,slug,title,description,event_at,place_name,place_address,place_url,place_image_url,capacity,share_count,locked";
  const uuidRefs = clean.filter((r) => UUID_RE.test(r));

  const queries = [
    supabase.from("invitation").select(cols).in("slug", clean),
  ];
  if (uuidRefs.length > 0) {
    queries.push(
      supabase.from("invitation").select(cols).in("id", uuidRefs),
    );
  }
  const results = await Promise.all(queries);

  const rows = new Map<string, Record<string, unknown>>();
  for (const { data } of results) {
    for (const r of (data ?? []) as Record<string, unknown>[]) {
      rows.set(r.id as string, r);
    }
  }
  if (rows.size === 0) return [];

  const ids = [...rows.keys()];
  const attendByInv = new Map<string, number>();
  const { data: responses } = await supabase
    .from("response")
    .select("invitation_id,rsvp_status,status")
    .in("invitation_id", ids);
  for (const r of responses ?? []) {
    const st = (r.rsvp_status ?? r.status) as string | null;
    if (st !== "attend") continue;
    const iid = r.invitation_id as string;
    attendByInv.set(iid, (attendByInv.get(iid) ?? 0) + 1);
  }

  // 공지 배지용 — 초대장별 공지 수 + 최신 공지 미리보기
  const noticeByInv = new Map<string, { count: number; latest: string | null }>();
  const { data: notices } = await supabase
    .from("notices")
    .select("invitation_id,title,body,created_at")
    .in("invitation_id", ids)
    .order("created_at", { ascending: false });
  for (const n of notices ?? []) {
    const iid = n.invitation_id as string;
    const e = noticeByInv.get(iid) ?? { count: 0, latest: null };
    e.count += 1;
    if (!e.latest) e.latest = (n.title || n.body) as string;
    noticeByInv.set(iid, e);
  }

  return ids.map((id) => {
    const r = rows.get(id)!;
    const ne = noticeByInv.get(id);
    return {
      ref: (r.slug ?? r.id) as string,
      id,
      title: r.title as string,
      description: (r.description as string | null) ?? null,
      eventAt: r.event_at as string,
      placeName: (r.place_name as string | null) ?? null,
      placeAddress: (r.place_address as string | null) ?? null,
      placeUrl: (r.place_url as string | null) ?? null,
      imageUrl: (r.place_image_url as string | null) ?? null,
      capacity: r.capacity as number,
      shareCount: (r.share_count as number) ?? 0,
      attendCount: attendByInv.get(id) ?? 0,
      locked: r.locked === true,
      noticeCount: ne?.count ?? 0,
      latestNotice: ne?.latest ?? null,
    };
  });
}

// 관리자: 링크 잠금/해제 — 일시 비활성화(데이터 보존). 영구 삭제와 분리 (REQ-034)
export async function setInvitationLocked(
  invitationRef: string,
  adminToken: string,
  locked: boolean,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }

  const { error } = await supabase
    .from("invitation")
    .update({ locked })
    .eq("id", invitation.id);

  if (error) {
    // locked 컬럼 미적용 환경 — 마이그레이션 필요
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath(`/i/${invitationRef}`);
  revalidatePath("/list");
  return { ok: true };
}

// 관리자: 초대장 삭제 — 응답은 FK on delete cascade로 함께 삭제됨
export async function deleteInvitation(
  invitationRef: string,
  adminToken: string,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }

  const { error } = await supabase
    .from("invitation")
    .delete()
    .eq("id", invitation.id);

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath("/list");
  return { ok: true };
}

// 관리자: 전체 초대장 삭제 — 마스터 키(ADMIN_TOKEN) 전용, 초대장별 토큰 불가
// response는 FK on delete cascade로 함께 삭제됨
export async function deleteAllInvitations(
  adminToken: string,
): Promise<ActionResult> {
  if (!isMasterToken(adminToken)) {
    return { ok: false, reason: "unauthorized" };
  }

  const supabase = createServiceClient();
  const { error } = await supabase
    .from("invitation")
    .delete()
    .neq("id", "00000000-0000-0000-0000-000000000000");

  if (error) {
    return { ok: false, reason: "error", message: error.message };
  }

  revalidatePath("/list");
  return { ok: true };
}

// URL 정규화 — 스킴 없으면 https:// 부착, 파싱 불가 시 null
function normalizeUrl(raw: string): string | null {
  const s = raw.trim();
  if (!s) return null;
  const withScheme = /^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//.test(s) ? s : `https://${s}`;
  try {
    const u = new URL(withScheme);
    return u.protocol === "http:" || u.protocol === "https:" ? withScheme : null;
  } catch {
    return null;
  }
}

// ── 공지사항 (notices) — REQ-086 ─────────────────────────────

export interface NoticeState {
  ok: boolean;
  notices: {
    id: string;
    title: string | null;
    body: string;
    imageUrl: string | null;
    createdAt: string;
    updatedAt: string;
    readCount: number;
    respondentReadCount: number;
    readByMe: boolean;
  }[];
  // 관리자 전용 통계 — adminToken이 유효할 때만 포함
  stats?: { attendeeCount: number } | null;
}

// 공지 목록 조회 — readerKey로 본인 확인 여부, adminToken으로 참석자 통계 포함 여부 결정
export async function getNoticesState(
  invitationRef: string,
  readerKey?: string,
  adminToken?: string,
): Promise<NoticeState> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation) return { ok: false, notices: [] };

  const isAdmin =
    typeof adminToken === "string" &&
    adminToken.length > 0 &&
    isAdminToken(adminToken, invitation.admin_token);

  const notices = await listNotices(
    supabase,
    invitation.id,
    typeof readerKey === "string" ? readerKey : null,
  );
  return {
    ok: true,
    notices,
    stats: isAdmin ? { attendeeCount: await countAttendees(supabase, invitation.id) } : null,
  };
}

export async function createNoticeAction(
  invitationRef: string,
  adminToken: string,
  title: string,
  body: string,
  imageUrl?: string | null,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }
  const trimmedBody = body.trim();
  if (!trimmedBody || trimmedBody.length > 1000) {
    return { ok: false, reason: "invalid" };
  }
  const result = await insertNotice(
    supabase,
    invitation.id,
    title.trim() || null,
    trimmedBody,
    imageUrl ?? null,
  );
  if (!result.ok) return { ok: false, reason: "error" };
  revalidatePath(`/i/${invitationRef}`);
  return { ok: true };
}

export async function updateNoticeAction(
  invitationRef: string,
  adminToken: string,
  noticeId: string,
  title: string,
  body: string,
  imageUrl?: string | null,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }
  const trimmedBody = body.trim();
  if (!trimmedBody || trimmedBody.length > 1000) {
    return { ok: false, reason: "invalid" };
  }
  const ok = await updateNotice(
    supabase,
    noticeId,
    invitation.id,
    title.trim() || null,
    trimmedBody,
    imageUrl,
  );
  if (!ok) return { ok: false, reason: "error" };
  revalidatePath(`/i/${invitationRef}`);
  return { ok: true };
}

export async function deleteNoticeAction(
  invitationRef: string,
  adminToken: string,
  noticeId: string,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation || !isAdminToken(adminToken, invitation.admin_token)) {
    return { ok: false, reason: "unauthorized" };
  }
  const ok = await deleteNotice(supabase, noticeId, invitation.id);
  if (!ok) return { ok: false, reason: "error" };
  revalidatePath(`/i/${invitationRef}`);
  return { ok: true };
}

// 공지 확인/해제 — readerKey는 응답자 respondent_key 또는 기기 임시 키
export async function toggleNoticeReadAction(
  invitationRef: string,
  noticeId: string,
  readerKey: string,
  read: boolean,
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation) return { ok: false, reason: "invalid" };
  const ok = read
    ? (await markNoticeRead(supabase, invitation.id, noticeId, readerKey)).ok
    : await unmarkNoticeRead(supabase, noticeId, readerKey);
  return ok ? { ok: true } : { ok: false, reason: "error" };
}
