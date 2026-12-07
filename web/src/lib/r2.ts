import { AwsClient } from "aws4fetch";

// Cloudflare R2 — 이미지 저장소 (Supabase Storage 대체)
// 공개 URL: R2_PUBLIC_BASE + "/" + key  (img.thinkthenrun.com 커스텀 도메인)
// S3 엔드포인트: https://<account>.r2.cloudflarestorage.com

const ACCOUNT_ID = process.env.R2_ACCOUNT_ID ?? "";
const ACCESS_KEY_ID = process.env.R2_ACCESS_KEY_ID ?? "";
const SECRET_ACCESS_KEY = process.env.R2_SECRET_ACCESS_KEY ?? "";
export const R2_BUCKET = process.env.R2_BUCKET ?? "wslrun-images";
export const R2_PUBLIC_BASE = (
  process.env.R2_PUBLIC_BASE ?? "https://img.thinkthenrun.com"
).replace(/\/$/, "");

const ENDPOINT = `https://${ACCOUNT_ID}.r2.cloudflarestorage.com`;

let client: AwsClient | null = null;
function r2(): AwsClient {
  if (!client) {
    client = new AwsClient({
      accessKeyId: ACCESS_KEY_ID,
      secretAccessKey: SECRET_ACCESS_KEY,
      service: "s3",
      region: "auto",
    });
  }
  return client;
}

function objectUrl(key: string): string {
  return `${ENDPOINT}/${R2_BUCKET}/${key.split("/").map(encodeURIComponent).join("/")}`;
}

export function r2PublicUrl(key: string): string {
  return `${R2_PUBLIC_BASE}/${key}`;
}

export async function r2Put(
  key: string,
  body: ArrayBuffer | Uint8Array | Blob | string,
  contentType: string,
): Promise<boolean> {
  // R2 S3는 Content-Length 필수 — fetch가 자동 설정하지 않는 런타임 대응
  const length =
    typeof body === "string"
      ? new TextEncoder().encode(body).length
      : body instanceof Blob
        ? body.size
        : body.byteLength;
  const res = await r2().fetch(objectUrl(key), {
    method: "PUT",
    body: body as BodyInit,
    headers: { "Content-Type": contentType, "Content-Length": String(length) },
  });
  if (!res.ok) {
    console.error("r2Put failed", key, res.status, (await res.text()).slice(0, 300));
  }
  return res.ok;
}

export async function r2Delete(keys: string[]): Promise<number> {
  // DeleteObjects — XML 본문, 최대 1000개
  let deleted = 0;
  for (let i = 0; i < keys.length; i += 1000) {
    const chunk = keys.slice(i, i + 1000);
    const xml =
      '<?xml version="1.0" encoding="UTF-8"?>' +
      '<Delete xmlns="http://s3.amazonaws.com/doc/2006-03-01/">' +
      chunk.map((k) => `<Object><Key>${escapeXml(k)}</Key></Object>`).join("") +
      "</Delete>";
    const res = await r2().fetch(
      `${ENDPOINT}/${R2_BUCKET}?delete`,
      { method: "POST", body: xml, headers: { "Content-Type": "application/xml" } },
    );
    if (res.ok) deleted += (await res.text()).split("<Deleted>").length - 1;
  }
  return deleted;
}

export async function r2Head(key: string): Promise<{ lastModified: Date } | null> {
  const res = await r2().fetch(objectUrl(key), { method: "HEAD" });
  if (!res.ok) return null;
  const lm = res.headers.get("last-modified");
  return { lastModified: lm ? new Date(lm) : new Date(0) };
}

export interface R2Object {
  key: string;
  size: number;
  lastModified: string | null;
}

// ListObjectsV2 — 전체 페이지네이션, prefix 필터
export async function r2List(prefix = ""): Promise<R2Object[]> {
  const out: R2Object[] = [];
  let token: string | null = null;
  do {
    const qs = new URLSearchParams({
      "list-type": "2",
      prefix,
      "max-keys": "1000",
    });
    if (token) qs.set("continuation-token", token);
    const res = await r2().fetch(`${ENDPOINT}/${R2_BUCKET}?${qs}`);
    if (!res.ok) return out;
    const xml = await res.text();
    for (const m of xml.matchAll(/<Contents>([\s\S]*?)<\/Contents>/g)) {
      const c = m[1];
      const key = /<Key>([\s\S]*?)<\/Key>/.exec(c)?.[1];
      if (!key) continue;
      out.push({
        key: decodeXml(key),
        size: Number(/<Size>(\d+)<\/Size>/.exec(c)?.[1] ?? 0),
        lastModified: /<LastModified>([\s\S]*?)<\/LastModified>/.exec(c)?.[1] ?? null,
      });
    }
    token = /<NextContinuationToken>([\s\S]*?)<\/NextContinuationToken>/.exec(xml)?.[1] ?? null;
    if (token) token = decodeXml(token);
  } while (token);
  return out;
}

function escapeXml(s: string): string {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}
function decodeXml(s: string): string {
  return s
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");
}
