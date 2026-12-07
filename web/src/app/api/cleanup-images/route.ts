import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { r2Delete, r2List, R2_PUBLIC_BASE } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 각 핸들러에서 await connection()으로 런타임 전용 표시

// 고아 이미지 정리 — Vercel Cron이 매일 호출 (vercel.json crons)
// invitation 테이블이 참조하지 않는 R2(wslrun-images) 객체를 삭제.
// 안전장치: og-default.png 유지, 업로드 후 24시간 이내 파일은 grace period로 유지.
// share-* 카톡 공유 임시 파일은 참조 여부와 무관하게 24시간 후 삭제.
// 초대장 만료(event_at 경과)와 무관 — row가 존재하고 참조가 있으면 유지.

const KEEP_FILES = new Set(["og-default.png"]);
const GRACE_MS = 24 * 60 * 60 * 1000;

export async function GET(req: NextRequest) {
  await connection();
  // Vercel Cron은 CRON_SECRET env가 있으면 Authorization: Bearer로 호출
  const secret = process.env.CRON_SECRET;
  if (secret && req.headers.get("authorization") !== `Bearer ${secret}`) {
    return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  }

  const supabase = createServiceClient();
  const now = Date.now();

  // 1) 참조 수집 — place_image_url(R2 공개 URL) / place_image_enc_path(객체 키)
  const referenced = new Set<string>();
  {
    const { data, error } = await supabase
      .from("invitation")
      .select("place_image_url, place_image_enc_path")
      .not("place_image_url", "is", null);
    if (error) {
      return NextResponse.json({ error: error.message }, { status: 500 });
    }
    for (const row of data ?? []) {
      const url = row.place_image_url as string | null;
      if (url?.startsWith(`${R2_PUBLIC_BASE}/`)) {
        referenced.add(
          decodeURIComponent(url.slice(R2_PUBLIC_BASE.length + 1).split("?")[0]),
        );
      }
      const enc = row.place_image_enc_path as string | null;
      if (enc) referenced.add(enc);
    }
  }

  // 2) R2 전체 객체 스캔 → 고아 판정
  const objects = await r2List();
  const toDelete: string[] = [];
  let kept = 0;
  for (const o of objects) {
    const base = o.key.split("/").pop() ?? o.key;
    const createdAt = o.lastModified ? Date.parse(o.lastModified) : 0;
    const inGrace = now - createdAt < GRACE_MS;
    if (KEEP_FILES.has(base) || inGrace || referenced.has(o.key)) {
      kept++;
      continue;
    }
    toDelete.push(o.key);
  }

  // 3) 삭제 (1000개 배치)
  const deleted = await r2Delete(toDelete);

  return NextResponse.json({
    ok: true,
    report: {
      bucket: "wslrun-images",
      scanned: objects.length,
      deleted,
      kept,
    },
  });
}
