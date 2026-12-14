// R2 PUT 업로드 헬퍼 — 사용법: node r2-put.mjs <key> <file> [contentType]
// web/.env.local의 R2_* 값을 읽는다. web/ 디렉터리에서 실행할 것.
import { AwsClient } from "aws4fetch";
import { readFileSync } from "node:fs";

const env = Object.fromEntries(
  readFileSync(".env.local", "utf8")
    .split("\n")
    .filter((l) => l.includes("=") && !l.startsWith("#"))
    .map((l) => {
      const i = l.indexOf("=");
      return [l.slice(0, i).trim(), l.slice(i + 1).trim()];
    }),
);
const [key, file, ctype = "application/octet-stream"] = process.argv.slice(2);
if (!key || !file) {
  console.error("usage: node r2-put.mjs <key> <file> [contentType]");
  process.exit(1);
}
const client = new AwsClient({
  accessKeyId: env.R2_ACCESS_KEY_ID,
  secretAccessKey: env.R2_SECRET_ACCESS_KEY,
  service: "s3",
  region: "auto",
});
const url = `https://${env.R2_ACCOUNT_ID}.r2.cloudflarestorage.com/${env.R2_BUCKET}/${key
  .split("/")
  .map(encodeURIComponent)
  .join("/")}`;
const res = await client.fetch(url, {
  method: "PUT",
  body: readFileSync(file),
  headers: { "Content-Type": ctype },
});
console.log(`R2 PUT ${key} -> HTTP ${res.status}`);
if (!res.ok) {
  console.error((await res.text()).slice(0, 300));
  process.exit(1);
}
