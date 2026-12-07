import { connection, NextRequest, NextResponse } from "next/server";
import { r2Delete, r2Head, r2Put, r2PublicUrl } from "@/lib/r2";

// 빌드 타임 프리렌더 방지 — 각 핸들러에서 await connection()으로 런타임 전용 표시

// 클라이언트(웹/앱) 이미지 업로드 프록시 — R2 S3 자격증명을 서버에만 두고
// 바이트를 받아 R2에 PUT한다. kind별 키 prefix로 구분.
// POST /api/image-upload  (raw body, x-upload-kind 헤더)
//   kind=preview → prev-<uuid>.jpg  (E2EE 픽셀화 미리보기)
//   kind=enc     → enc-<uuid>.bin   (E2EE 암호문)
//   kind=share   → share-<ts>.jpg   (카톡 공유용 워터마크 원본)
//   kind=public  → pub-<uuid>.<ext> (공개 이미지)
// DELETE /api/image-upload {keys:[...]} — 최근 24h + 허용 prefix만 삭제

const MAX_BYTES = 20 * 1024 * 1024;
const ALLOWED_DELETE_PREFIX = /^(prev|enc|share|pub|app)-/;
const DAY_MS = 24 * 60 * 60 * 1000;

const KIND_PREFIX: Record<string, string> = {
  preview: "prev",
  enc: "enc",
  share: "share",
  public: "pub",
};

export async function POST(req: NextRequest) {
  await connection();
  const kind = req.headers.get("x-upload-kind") ?? "";
  const prefix = KIND_PREFIX[kind];
  if (!prefix) {
    return NextResponse.json({ error: "invalid kind" }, { status: 400 });
  }
  const contentType = req.headers.get("content-type") ?? "application/octet-stream";
  if (kind !== "enc" && !contentType.startsWith("image/")) {
    return NextResponse.json({ error: "image only" }, { status: 415 });
  }

  const buf = await req.arrayBuffer();
  if (buf.byteLength === 0 || buf.byteLength > MAX_BYTES) {
    return NextResponse.json({ error: "size" }, { status: 413 });
  }

  const ext =
    kind === "enc"
      ? "bin"
      : kind === "public"
        ? (contentType.split("/")[1] ?? "jpg").replace("jpeg", "jpg")
        : "jpg";
  const key = `${prefix}-${crypto.randomUUID()}.${ext}`;

  const ok = await r2Put(key, buf, contentType);
  if (!ok) {
    return NextResponse.json({ error: "upload failed" }, { status: 502 });
  }
  return NextResponse.json({ ok: true, url: r2PublicUrl(key), path: key });
}

export async function DELETE(req: NextRequest) {
  await connection();
  let keys: unknown;
  try {
    keys = (await req.json()).keys;
  } catch {
    return NextResponse.json({ error: "bad json" }, { status: 400 });
  }
  if (!Array.isArray(keys)) {
    return NextResponse.json({ error: "keys required" }, { status: 400 });
  }
  const now = Date.now();
  const deletable: string[] = [];
  for (const k of keys.slice(0, 20)) {
    if (typeof k !== "string" || !ALLOWED_DELETE_PREFIX.test(k)) continue;
    const meta = await r2Head(k);
    if (meta && now - meta.lastModified.getTime() < DAY_MS) {
      deletable.push(k);
    }
  }
  const deleted = await r2Delete(deletable);
  return NextResponse.json({ ok: true, deleted });
}
