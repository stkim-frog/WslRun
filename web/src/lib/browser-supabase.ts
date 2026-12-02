import { createClient, type SupabaseClient } from "@supabase/supabase-js";

// 브라우저(anon 키) Supabase 클라이언트 — E2EE 업로드(미리보기/암호문)용
// 서비스 롤 키는 절대 클라이언트에 두지 않음
let client: SupabaseClient | null = null;

export function getBrowserSupabase(): SupabaseClient {
  if (!client) {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
    if (!url || !key) throw new Error("Supabase 공개 환경변수가 없습니다");
    client = createClient(url, key);
  }
  return client;
}
