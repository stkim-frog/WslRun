"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createServiceClient } from "@/lib/supabase";
import { createUniqueSlug, findInvitationByRef } from "@/lib/slug";

export interface ActionResult {
  ok: boolean;
  reason?: string;
  message?: string;
}

const IMAGE_BUCKET = "place-images";
const IMAGE_EXT = /^(jpe?g|png|webp|gif|avif)$/i;

export async function createInvitation(formData: FormData): Promise<void> {
  const supabase = createServiceClient();

  const title = String(formData.get("title") ?? "").trim();
  const eventAt = String(formData.get("event_at") ?? "");
  const capacity = Number(formData.get("capacity") ?? 0);
  if (!title || !eventAt || !Number.isInteger(capacity) || capacity <= 0) {
    redirect("/?error=invalid");
  }

  // 장소 사진 업로드 (선택)
  let placeImageUrl: string | null = null;
  const image = formData.get("image");
  if (image instanceof File && image.size > 0) {
    const ext = image.name.split(".").pop() ?? "jpg";
    if (!IMAGE_EXT.test(ext)) {
      redirect("/?error=image_type");
    }
    const path = `${crypto.randomUUID()}.${ext}`;
    const { error: uploadError } = await supabase.storage
      .from(IMAGE_BUCKET)
      .upload(path, image, { contentType: image.type, upsert: false });
    if (uploadError) {
      redirect("/?error=upload");
    }
    placeImageUrl = supabase.storage.from(IMAGE_BUCKET).getPublicUrl(path)
      .data.publicUrl;
  }

  const slug = await createUniqueSlug(supabase);

  const { data, error } = await supabase
    .from("invitation")
    .insert({
      slug,
      title,
      description: String(formData.get("description") ?? "").trim() || null,
      event_at: new Date(eventAt).toISOString(),
      place_name: String(formData.get("place_name") ?? "").trim() || null,
      place_address: String(formData.get("place_address") ?? "").trim() || null,
      place_lat: numOrNull(formData.get("place_lat")),
      place_lng: numOrNull(formData.get("place_lng")),
      place_image_url: placeImageUrl,
      capacity,
    })
    .select("id, admin_token, slug")
    .single();

  if (error || !data) {
    redirect("/?error=create");
  }

  redirect(`/i/${data.slug ?? data.id}?t=${data.admin_token}`);
}

export async function submitResponse(
  invitationRef: string,
  guestName: string,
  status: "attend" | "decline" | "maybe",
): Promise<ActionResult> {
  const supabase = createServiceClient();
  const invitation = await findInvitationByRef(supabase, invitationRef);
  if (!invitation) {
    return { ok: false, reason: "not_found" };
  }

  const { data, error } = await supabase.rpc("respond_to_invitation", {
    p_invitation: invitation.id,
    p_name: guestName,
    p_status: status,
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

function numOrNull(v: FormDataEntryValue | null): number | null {
  if (v === null || v === "") return null;
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}
