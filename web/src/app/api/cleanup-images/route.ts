import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { r2Delete, r2List, R2_PUBLIC_BASE } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 각 핸들러에서 await connection()으로 런타임 전용 표시

// 고아 이미지 정리 — Vercel Cron이 매일 호출 (vercel.json crons)
// invitation 테이블이 참조하지 않는 R2(wslrun-images) 객체를 삭제.
// 안전장치: og-default.png 유지, 업로드 후 24시간 이내 파일은 grace period로 유지.
// share-* 카톡 공유 임시 파일은 참조 여부와 무관하게 24시간 후 삭제.
// 초대장 만료(event_at 경과)와 무관 — row가 존재하고 참조가 있으면 유지.
// AI 이미지 풀(유료 포함)은 ai-image-index.json 등록 경로를 참조로 간주해
// 초대장 삭제 후에도 보존 — 인덱스는 재사용 자산 풀이며, 미보호 시
// 초대장 전량 삭제 시 유료 이미지까지 소실되고 캐시가 dead URL을 반환한다.
// Pixabay 추천 풀(pixabay-image-index.json)도 동일하게 보호 —
// Pixabay 장애 시 폴백용으로 보관된 이미지이므로 삭제하지 않는다.

const KEEP_FILES = new Set(["og-default.png"]);
// 이미지가 아닌 자산 prefix — BGM 음원(bgm/*.mp3)은 invitation가 참조하지
// 않으므로 별도 보호 필요. 삭제 시 전체 카탈로그 음원이 소실된다.
const KEEP_PREFIXES = ["bgm/"];
const GRACE_MS = 24 * 60 * 60 * 1000;
// generate-image/route.ts의 USAGE_BUCKET/IMAGE_INDEX_PATH와 동일 값 —
// route 파일 간 import 대신 상수 중복 (Next.js route export 제약 회피).
const USAGE_BUCKET = "api-usage";
const INDEX_PATHS = ["ai-image-index.json", "pixabay-image-index.json"];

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

  // 1-2) 재사용 이미지 풀 보호 — 인덱스(ai-image-index, pixabay-image-index)의
  // 등록 경로를 참조로 추가. 인덱스에 있는 이미지는 generate-image/
  // pixabay-suggest가 재사용하는 자산 풀(유료 paid 포함)이므로 초대장
  // 참조가 없어도 삭제하지 않는다. 인덱스에서 밀려난 항목만 고아 정리
  // 대상이 된다. 인덱스 로드 실패 시 보호 없이 진행.
  for (const indexPath of INDEX_PATHS) {
    try {
      const { data: indexFile } = await supabase.storage
        .from(USAGE_BUCKET)
        .download(indexPath);
      if (indexFile) {
        const index = JSON.parse(await indexFile.text()) as Record<
          string,
          { path?: unknown }
        >;
        for (const entry of Object.values(index)) {
          if (typeof entry?.path === "string" && entry.path) {
            referenced.add(entry.path);
          }
        }
      }
    } catch {
      // 인덱스 없음/파싱 실패 — 해당 풀 보호 없이 진행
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
    if (
      KEEP_FILES.has(base) ||
      KEEP_PREFIXES.some((p) => o.key.startsWith(p)) ||
      inGrace ||
      referenced.has(o.key)
    ) {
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
