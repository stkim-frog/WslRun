import { createClient, SupabaseClient } from "@supabase/supabase-js";

export interface Invitation {
  id: string;
  slug: string | null;
  title: string;
  description: string | null;
  event_at: string;
  place_name: string | null;
  place_address: string | null;
  place_lat: number | null;
  place_lng: number | null;
  place_image_url: string | null;
  place_image_enc_path?: string | null;
  response_pubkey?: string | null;
  place_url: string | null;
  capacity: number;
  admin_token: string;
  share_count: number;
  rec_count: number;
  locked?: boolean;
  bgm?: string | null;
  created_at: string;
}

export interface InvitationResponse {
  id: string;
  invitation_id: string;
  guest_name: string | null;
  status: "attend" | "decline" | "maybe" | null;
  ciphertext?: string | null;
  rsvp_status?: "attend" | "decline" | "maybe" | null;
  respondent_key?: string | null;
  invited_via: string | null;
  created_at: string;
}

// 서버 액션/라우트에서만 사용 — 서비스 롤 키 (RLS 우회, 절대 클라이언트에 노출 금지)
export function createServiceClient(): SupabaseClient {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) {
    throw new Error("Supabase 환경변수가 설정되지 않았습니다 (.env.local 확인)");
  }
  return createClient(url, key);
}
