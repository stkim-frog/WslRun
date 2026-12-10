import { connection, NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";
import { r2Delete, r2List, R2_PUBLIC_BASE } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 각 핸들러에서 await connection()으로 런타임 전용 표시

// 고아 이미지 정리 — Vercel Cron이 매일 호출 (vercel.json crons)
// 삭제 대상은 AI 생성 이미지(ai/*.jpg)뿐 — 무료 생성분 중 invitation과
// 재사용 인덱스 어디에도 참조되지 않는 고아 파일만 정리한다.
// 사용자 업로드 사진(루트 uuid), bgm/ 음원, share-* 카톡 임시 파일 등
// 그 외 모든 R2 객체는 삭제하지 않는다.
// 안전장치: og-default.png 유지, 업로드 후 24시간 이내 파일은 grace period로 유지.
// 유료 AI 이미지는 인덱스에서 밀려나지 않고 등록 경로가 참조로 보호된다.
// ai-image-index 로드 실패(인덱스 부재 제외) 시 유료/무료 구분이 불가하므로
// 삭제를 전면 중단한다.

const KEEP_FILES = new Set(["og-default.png"]);
// 삭제 허용 prefix — AI 생성 이미지만. 그 외 객체는 스캔해도 건드리지 않는다.
const DELETE_PREFIXES = ["ai/"];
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
  // pixabay-suggest가 재사용하는 자산 풀이므로 초대장 참조가 없어도
  // 삭제하지 않는다. 유료(paid) AI 이미지는 인덱스에서 밀려나지 않으므로
  // 항상 보호된다. ai-image-index 로드 실패 시 유료/무료 구분이 불가해
  // 삭제를 전면 중단한다 (보호 없이 진행 시 유료 이미지 소실 위험).
  let indexLoaded = false;
  for (const indexPath of INDEX_PATHS) {
    try {
      const { data: indexFile, error: indexError } = await supabase.storage
        .from(USAGE_BUCKET)
        .download(indexPath);
      if (indexError) {
        // 파일 자체가 없는 경우(미생성)는 빈 인덱스로 간주 — 유료 이미지가
        // 아직 없으므로 안전. 그 외 오류는 보호 불가 상태로 간주.
        const missing =
          indexError.status === 404 ||
          indexError.statusCode === "not_found" ||
          /not found|does not exist/i.test(indexError.message ?? "");
        if (indexPath === "ai-image-index.json") {
          indexLoaded = missing;
        }
        continue;
      }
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
        if (indexPath === "ai-image-index.json") indexLoaded = true;
      }
    } catch {
      // 인덱스 없음/파싱 실패 — 해당 풀 보호 없이 진행
    }
  }
  if (!indexLoaded) {
    return NextResponse.json({
      ok: true,
      skipped: "ai-image-index unavailable — paid images cannot be distinguished",
    });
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
      !DELETE_PREFIXES.some((p) => o.key.startsWith(p)) ||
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
