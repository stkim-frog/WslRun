import { NextRequest, NextResponse } from "next/server";
import { createServiceClient } from "@/lib/supabase";

// 고아 이미지 정리 — Vercel Cron이 매일 호출 (vercel.json crons)
// invitation 테이블이 참조하지 않는 place-images / place-images-enc 객체를 삭제.
// 안전장치: og-default.png 유지, 업로드 후 24시간 이내 파일은 grace period로 유지,
// share-* 카톡 공유 임시 파일은 참조 여부와 무관하게 24시간 후 삭제.

const BUCKETS = ["place-images", "place-images-enc"] as const;
const KEEP_FILES = new Set(["og-default.png"]);
const GRACE_MS = 24 * 60 * 60 * 1000;
const LIST_PAGE = 1000;

type Obj = { name: string; path: string; createdAt: number };

async function listAll(
  supabase: ReturnType<typeof createServiceClient>,
  bucket: string,
  prefix = "",
): Promise<Obj[]> {
  const out: Obj[] = [];
  for (let offset = 0; ; offset += LIST_PAGE) {
    const { data, error } = await supabase.storage
      .from(bucket)
      .list(prefix, {
        limit: LIST_PAGE,
        offset,
        sortBy: { column: "name", order: "asc" },
      });
    if (error) throw new Error(`${bucket} list 실패: ${error.message}`);
    if (!data?.length) break;
    for (const item of data) {
      // 폴더 항목(id 없음)은 재귀, 파일은 수집
      if (!item.id) {
        const sub = await listAll(supabase, bucket, `${prefix}${item.name}/`);
        out.push(...sub);
      } else {
        out.push({
          name: item.name,
          path: `${prefix}${item.name}`,
          createdAt: item.created_at ? Date.parse(item.created_at) : 0,
        });
      }
    }
    if (data.length < LIST_PAGE) break;
  }
  return out;
}

export async function GET(req: NextRequest) {
  // Vercel Cron은 CRON_SECRET env가 있으면 Authorization: Bearer로 호출
  const secret = process.env.CRON_SECRET;
  if (secret && req.headers.get("authorization") !== `Bearer ${secret}`) {
    return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  }

  const supabase = createServiceClient();
  const now = Date.now();

  // 1) 참조 수집 — invitation.place_image_url(공개 URL) / place_image_enc_path(버킷 내 경로)
  const referenced = new Set<string>();
  const encReferenced = new Set<string>();
  {
    const { data, error } = await supabase
      .from("invitation")
      .select("place_image_url, place_image_enc_path")
      .not("place_image_url", "is", null);
    if (error) {
      return NextResponse.json({ error: error.message }, { status: 500 });
    }
    const marker = "/place-images/";
    for (const row of data ?? []) {
      const url = row.place_image_url as string | null;
      if (url?.includes(marker)) {
        referenced.add(url.slice(url.indexOf(marker) + marker.length).split("?")[0]);
      }
      const enc = row.place_image_enc_path as string | null;
      if (enc) encReferenced.add(enc);
    }
  }

  // 2) 버킷별 고아 판정 + 삭제
  const report: Record<string, { scanned: number; deleted: number; kept: number }> = {};
  for (const bucket of BUCKETS) {
    const isEnc = bucket === "place-images-enc";
    const refs = isEnc ? encReferenced : referenced;
    const objects = await listAll(supabase, bucket);
    const toDelete: string[] = [];
    let kept = 0;
    for (const o of objects) {
      const base = o.path.split("/").pop() ?? o.path;
      const inGrace = now - o.createdAt < GRACE_MS;
      const isReferenced = refs.has(o.path);
      // 초대장 만료(event_at 경과)와 무관 — row가 존재하고 참조가 있으면 유지.
      // share-* 임시 파일은 invitation이 참조하지 않으므로 grace 이후 자연 삭제됨.
      if (KEEP_FILES.has(base) || inGrace || isReferenced) {
        kept++;
        continue;
      }
      toDelete.push(o.path);
    }
    // 500개씩 배치 삭제
    let deleted = 0;
    for (let i = 0; i < toDelete.length; i += 500) {
      const chunk = toDelete.slice(i, i + 500);
      const { error } = await supabase.storage.from(bucket).remove(chunk);
      if (error) {
        return NextResponse.json(
          { error: `${bucket} 삭제 실패: ${error.message}`, report },
          { status: 500 },
        );
      }
      deleted += chunk.length;
    }
    report[bucket] = { scanned: objects.length, deleted, kept };
  }

  return NextResponse.json({ ok: true, report });
}
