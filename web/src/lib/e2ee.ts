// 장소 사진 E2EE — 클라이언트 전용 (WebCrypto + canvas)
// 서버에는 암호문과 공개 미리보기만 저장. 키는 URL fragment(#k=) 또는
// 생성자 기기 localStorage에만 존재.
import { WATERMARK_PNG_BASE64, WATERMARK_REF_HEIGHT, WATERMARK_REF_WIDTH } from "./watermark";

export const ENC_BUCKET = "place-images-enc";
export const PUBLIC_BUCKET = "place-images";
export const IMGKEY_PENDING = "wslrun:imgkey:pending";
export const imgKeyStorageKey = (ref: string) => `wslrun:imgkey:${ref}`;

// ---------- base64url ----------
export function bufToB64Url(buf: ArrayBuffer | Uint8Array): string {
  const bytes = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

export function b64UrlToBytes(s: string): Uint8Array<ArrayBuffer> {
  const b64 = s.replaceAll("-", "+").replaceAll("_", "/");
  const pad = b64.length % 4 === 0 ? "" : "=".repeat(4 - (b64.length % 4));
  const bin = atob(b64 + pad);
  const out = new Uint8Array(new ArrayBuffer(bin.length));
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

// ---------- AES-256-GCM ----------
// 포맷: nonce(12B) || ciphertext||tag — 앱(Flutter cryptography)과 동일 규격
export async function generateImageKey(): Promise<{
  key: CryptoKey;
  keyB64: string;
}> {
  const raw = crypto.getRandomValues(new Uint8Array(32));
  const key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, [
    "encrypt",
    "decrypt",
  ]);
  return { key, keyB64: bufToB64Url(raw) };
}

export async function encryptBytes(
  data: Uint8Array<ArrayBuffer>,
  key: CryptoKey,
): Promise<Uint8Array<ArrayBuffer>> {
  const nonce = crypto.getRandomValues(new Uint8Array(new ArrayBuffer(12)));
  const ct = new Uint8Array(
    await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce }, key, data),
  );
  const out = new Uint8Array(new ArrayBuffer(12 + ct.length));
  out.set(nonce, 0);
  out.set(ct, 12);
  return out;
}

export async function decryptBytes(
  enc: Uint8Array,
  keyB64: string,
): Promise<Uint8Array<ArrayBuffer>> {
  const raw = b64UrlToBytes(keyB64);
  const key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, [
    "decrypt",
  ]);
  const plain = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: enc.slice(0, 12) as Uint8Array<ArrayBuffer> },
    key,
    enc.slice(12) as Uint8Array<ArrayBuffer>,
  );
  return new Uint8Array(plain);
}

// ---------- 이미지 처리 ----------
export interface ProcessedPlaceImage {
  previewBlob: Blob; // ~800px 워터마크 JPEG — OG/카톡/목록 미리보기
  encBytes: Uint8Array<ArrayBuffer>; // AES-GCM 암호문 (nonce||ct||tag)
  keyB64: string;
}

let overlayImgPromise: Promise<HTMLImageElement> | null = null;
function loadOverlay(): Promise<HTMLImageElement> {
  overlayImgPromise ??= new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error("watermark overlay load failed"));
    img.src = `data:image/png;base64,${WATERMARK_PNG_BASE64}`;
  });
  return overlayImgPromise;
}

// 서버(resizeImage)와 동일 규칙: 폭 비례 스케일, 높이 ≤ 50% 제약, 우하단 합성
function drawWatermark(
  ctx: CanvasRenderingContext2D,
  overlay: HTMLImageElement,
  w: number,
  h: number,
) {
  const scale = Math.min(
    w / WATERMARK_REF_WIDTH,
    (h / WATERMARK_REF_HEIGHT) * 0.5,
  );
  const ow = Math.round(WATERMARK_REF_WIDTH * scale);
  const oh = Math.round(WATERMARK_REF_HEIGHT * scale);
  ctx.drawImage(overlay, w - ow, h - oh, ow, oh);
}

function canvasToJpeg(
  canvas: HTMLCanvasElement,
  quality: number,
): Promise<Blob> {
  return new Promise((resolve, reject) =>
    canvas.toBlob(
      (b) => (b ? resolve(b) : reject(new Error("toBlob failed"))),
      "image/jpeg",
      quality,
    ),
  );
}

function drawResized(
  bitmap: ImageBitmap,
  maxDim: number,
  overlay: HTMLImageElement,
): HTMLCanvasElement {
  const scale = Math.min(1, maxDim / Math.max(bitmap.width, bitmap.height));
  const w = Math.max(1, Math.round(bitmap.width * scale));
  const h = Math.max(1, Math.round(bitmap.height * scale));
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas 2d context unavailable");
  ctx.drawImage(bitmap, 0, 0, w, h);
  drawWatermark(ctx, overlay, w, h);
  return canvas;
}

async function blobToBytes(blob: Blob): Promise<Uint8Array<ArrayBuffer>> {
  return new Uint8Array(await blob.arrayBuffer());
}

// 원본 → 워터마크 풀사이즈(1600) + 미리보기(800) + 암호화
export async function processPlaceImage(
  file: File,
): Promise<ProcessedPlaceImage> {
  const bitmap = await createImageBitmap(file, {
    imageOrientation: "from-image",
  });
  try {
    const overlay = await loadOverlay();
    const fullCanvas = drawResized(bitmap, 1600, overlay);
    const previewCanvas = drawResized(bitmap, 800, overlay);
    const [fullBlob, previewBlob, { key, keyB64 }] = await Promise.all([
      canvasToJpeg(fullCanvas, 0.85),
      canvasToJpeg(previewCanvas, 0.8),
      generateImageKey(),
    ]);
    const encBytes = await encryptBytes(await blobToBytes(fullBlob), key);
    return { previewBlob, encBytes, keyB64 };
  } finally {
    bitmap.close();
  }
}

// ---------- 키 보관 ----------
// 생성 직후 pending → 상세 페이지에서 slug 키로 이관. 수신자는 #k= fragment로 수신.
export function adoptPendingImageKey(ref: string): string | null {
  const pending = window.localStorage.getItem(IMGKEY_PENDING);
  if (!pending) return null;
  window.localStorage.setItem(imgKeyStorageKey(ref), pending);
  window.localStorage.removeItem(IMGKEY_PENDING);
  return pending;
}

// 해시 #k= → localStorage 순으로 키 탐색 (발견 시 localStorage에도 저장).
// pending 키는 생성 직후 리다이렉트(?t= 관리자 파라미터)에서만 이관 —
// 다른 초대장 페이지에서 잘못 귀속되는 것을 방지.
export function resolveImageKey(ref: string): string | null {
  const hash = window.location.hash;
  const m = /[#&]k=([A-Za-z0-9_-]+)/.exec(hash);
  if (m) {
    window.localStorage.setItem(imgKeyStorageKey(ref), m[1]);
    return m[1];
  }
  const saved = window.localStorage.getItem(imgKeyStorageKey(ref));
  if (saved) return saved;
  // 생성 직후(?t=) 또는 관리자(토큰 보유) 컨텍스트에서만 pending 이관
  const isOwnerContext =
    new URLSearchParams(window.location.search).has("t") ||
    window.localStorage.getItem(`wslrun_admin:${ref}`) != null;
  if (isOwnerContext) {
    return adoptPendingImageKey(ref);
  }
  return null;
}
