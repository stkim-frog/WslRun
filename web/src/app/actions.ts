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

export interface ActionResult {
  ok: boolean;
  reason?: string;
  message?: string;
}

const IMAGE_BUCKET = "place-images";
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

// 장소 사진 업로드 공통 — 성공 시 public URL, 실패 시 error 코드
async function uploadPlaceImage(
  supabase: ReturnType<typeof createServiceClient>,
  image: File,
  title: string,
): Promise<{ url: string | null; error?: string }> {
  const ext = image.name.split(".").pop() ?? "jpg";
  if (!IMAGE_EXT.test(ext)) return { url: null, error: "image_type" };
  if (image.size > 15 * 1024 * 1024) return { url: null, error: "image_size" };
  const { data: uploadData, contentType, ext: outExt } = await resizeImage(image, title);
  const path = `${crypto.randomUUID()}.${outExt}`;
  const { error: uploadError } = await supabase.storage
    .from(IMAGE_BUCKET)
    .upload(path, uploadData, { contentType, upsert: false });
  if (uploadError) return { url: null, error: "upload" };
  return {
    url: supabase.storage.from(IMAGE_BUCKET).getPublicUrl(path).data.publicUrl,
  };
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
      const { url, error } = await uploadPlaceImage(supabase, image, title);
      if (error) redirect(`/create?error=${error}`);
      placeImageUrl = url;
    }
  }

  const slug = await createUniqueSlug(supabase);

  const insertPayload = {
    slug,
    title,
    description: String(formData.get("description") ?? "").trim() || null,
    event_at: new Date(eventAt).toISOString(),
    place_name: String(formData.get("place_name") ?? "").trim() || null,
    place_address: String(formData.get("place_address") ?? "").trim() || null,
    place_image_url: placeImageUrl,
    ...(placeImageEncPath ? { place_image_enc_path: placeImageEncPath } : {}),
    place_url: normalizeUrl(String(formData.get("place_url") ?? "")),
    capacity,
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
      const { url, error } = await uploadPlaceImage(supabase, image, title);
      if (error) return { ok: false, reason: error };
      placeImageUrl = url;
      placeImageEncPath = null; // 공개 이미지는 암호문 경로 제거
    }
  }

  const updatePayload = {
    title,
    description: String(formData.get("description") ?? "").trim() || null,
    event_at: new Date(eventAt).toISOString(),
    place_name: String(formData.get("place_name") ?? "").trim() || null,
    place_address: String(formData.get("place_address") ?? "").trim() || null,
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
      const { url, error } = await uploadPlaceImage(
        supabase,
        image,
        invitation.title,
      );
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

export interface RecommendedItem {
  ref: string;
  id: string;
  title: string;
  eventAt: string;
  placeName: string | null;
  imageUrl: string | null;
  recCount: number;
}

// 추천 모임 — 내가 응답한 이름(브라우저 localStorage)과 함께 참석한 멤버가 있는 초대장.
// 앱 list_screen._loadInvitations의 추천 로직과 동일 (최대 5건, 노출 시 rec_count 증가)
export async function getRecommendedInvitations(
  names: string[],
): Promise<RecommendedItem[]> {
  const clean = names.map((n) => n.trim()).filter((n) => n.length > 0).slice(0, 20);
  if (clean.length === 0) return [];

  const supabase = createServiceClient();
  const { data: matched } = await supabase
    .from("response")
    .select("invitation_id,guest_name")
    .eq("status", "attend")
    .in("guest_name", clean);
  if (!matched || matched.length === 0) return [];

  const byInv = new Map<string, Set<string>>();
  for (const r of matched) {
    const iid = r.invitation_id as string;
    const set = byInv.get(iid) ?? new Set<string>();
    set.add(r.guest_name as string);
    byInv.set(iid, set);
  }

  const { data: recs } = await supabase
    .from("invitation")
    .select("id,slug,title,event_at,place_name,place_image_url,rec_count,created_at")
    .in("id", [...byInv.keys()])
    .order("created_at", { ascending: false })
    .limit(20);
  if (!recs || recs.length === 0) return [];

  const sorted = recs
    .map((r) => ({
      row: r,
      matched: byInv.get(r.id as string)?.size ?? 0,
    }))
    .sort((a, b) => {
      if (a.matched !== b.matched) return b.matched - a.matched;
      return String(b.row.created_at).localeCompare(String(a.row.created_at));
    })
    .slice(0, 5);

  // 추천 노출 카운트 증가 — 실패해도 목록 표시는 진행
  const ids = sorted.map((s) => s.row.id as string);
  void supabase
    .rpc("bump_rec_count", { p_ids: ids })
    .then(() => {}, () => {});

  return sorted.map(({ row }) => ({
    ref: (row.slug ?? row.id) as string,
    id: row.id as string,
    title: row.title as string,
    eventAt: row.event_at as string,
    placeName: row.place_name as string | null,
    imageUrl: row.place_image_url as string | null,
    recCount: (row.rec_count as number) ?? 0,
  }));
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
