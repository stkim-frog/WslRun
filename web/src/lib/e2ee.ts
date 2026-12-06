// 장소 사진 E2EE — 클라이언트 전용 (WebCrypto + canvas)
// 서버에는 암호문과 공개 미리보기만 저장. 키는 URL fragment(#k=) 또는
// 생성자 기기 localStorage에만 존재.
import {
  WM_LAYOUT,
  WM_PEN_FONT,
  WM_SCRIPT_FONT,
  WATERMARK_REF_HEIGHT,
  WATERMARK_REF_WIDTH,
  penFontSize,
  sanitizeWatermarkTitle,
} from "./watermark";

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

// 워터마크 폰트 — /fonts/*.ttf 를 FontFace로 로드 (최초 1회)
let fontsPromise: Promise<void> | null = null;
function ensureWatermarkFonts(): Promise<void> {
  fontsPromise ??= (async () => {
    const load = async (family: string, file: string) => {
      const face = new FontFace(family, `url(/fonts/${file})`);
      await face.load();
      document.fonts.add(face);
    };
    await Promise.all([
      load(WM_SCRIPT_FONT, "GreatVibes.ttf"),
      load(WM_PEN_FONT, "NanumPenScript.ttf"),
    ]);
  })();
  return fontsPromise;
}

// 서버(buildWatermarkSvg)·앱과 동일 규격: ref 800x240, 우하단,
// "PHOTOGRAPH"(스크립트, 중앙) + 모임 이름(필기체, 우측 정렬) 2줄.
// 폰트 로드 실패 시 텍스트 없이 진행하지 않고 호출부 catch로 폴백.
function drawWatermark(
  ctx: CanvasRenderingContext2D,
  title: string,
  w: number,
  h: number,
) {
  const scale = Math.min(
    w / WATERMARK_REF_WIDTH,
    (h / WATERMARK_REF_HEIGHT) * 0.5,
  );
  const L = WM_LAYOUT;
  const t = sanitizeWatermarkTitle(title);

  ctx.save();
  ctx.translate(w - WATERMARK_REF_WIDTH * scale, h - WATERMARK_REF_HEIGHT * scale);
  ctx.scale(scale, scale);
  ctx.textBaseline = "alphabetic";
  // 그림자 대신 8방향 외곽선 — 밝은 배경에서도 워터마크가 보이도록
  ctx.shadowColor = "transparent";
  const OUTLINE = "rgba(0,0,0,0.55)";
  const OFFSETS: ReadonlyArray<readonly [number, number]> = [
    [2, 0], [-2, 0], [0, 2], [0, -2],
    [1.4, 1.4], [-1.4, -1.4], [1.4, -1.4], [-1.4, 1.4],
  ];
  const stroke = (text: string, x: number, y: number) => {
    ctx.fillStyle = OUTLINE;
    for (const [dx, dy] of OFFSETS) ctx.fillText(text, x + dx, y + dy);
  };
  const fill = (text: string, x: number, y: number, alpha: number) => {
    ctx.fillStyle = "#ffffff";
    ctx.globalAlpha = alpha;
    ctx.fillText(text, x, y);
  };

  ctx.textAlign = "center";
  ctx.font = `${L.scriptSize}px "${WM_SCRIPT_FONT}"`;
  stroke("PHOTOGRAPH", L.scriptCenterX, L.scriptBaselineY);
  fill("PHOTOGRAPH", L.scriptCenterX, L.scriptBaselineY, 0.8);

  ctx.textAlign = "right";
  let size = penFontSize(t);
  ctx.font = `${size}px "${WM_PEN_FONT}"`;
  // 캔버스 실측으로 maxWidth 맞춤 (서버 추정치와 미세 차이 보정)
  while (
    size > L.penMinSize &&
    ctx.measureText(t).width > L.penMaxWidth
  ) {
    size -= 2;
    ctx.font = `${size}px "${WM_PEN_FONT}"`;
  }
  stroke(t, L.penRightX, L.penBaselineY);
  fill(t, L.penRightX, L.penBaselineY, 0.82);

  ctx.restore();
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
  title: string,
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
  drawWatermark(ctx, title, w, h);
  return canvas;
}

// Private 미리보기 — 픽셀화(장변 64px 모자이크) + 대각선 반복 워터마크.
// "장소/분위기 힌트는 남기되 세부 식별 불가" 수준 (REQ-035 이미지 2경로).
const PREVIEW_PIXEL_DIM = 64;
const PREVIEW_WATERMARK_TEXT_FALLBACK = "PRIVATE";

function drawPixelatedPreview(
  bitmap: ImageBitmap,
  title: string,
): HTMLCanvasElement {
  // 1) 픽셀화 — 장변 PREVIEW_PIXEL_DIM으로 축소 후 부드럽게 업스케일,
  //    다시 미세 블록 느낌을 위해 두 단계 리샘플
  const scale = Math.min(
    1,
    PREVIEW_PIXEL_DIM / Math.max(bitmap.width, bitmap.height),
  );
  const pw = Math.max(1, Math.round(bitmap.width * scale));
  const ph = Math.max(1, Math.round(bitmap.height * scale));
  const small = document.createElement("canvas");
  small.width = pw;
  small.height = ph;
  const sctx = small.getContext("2d");
  if (!sctx) throw new Error("canvas 2d context unavailable");
  sctx.imageSmoothingEnabled = true;
  sctx.drawImage(bitmap, 0, 0, pw, ph);

  // 2) 800px 폭으로 업스케일 (픽셀 블록 유지)
  const w = 800;
  const h = Math.max(1, Math.round((ph / pw) * w));
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("canvas 2d context unavailable");
  ctx.imageSmoothingEnabled = false;
  ctx.drawImage(small, 0, 0, w, h);

  // 3) 대각선 반복 워터마크 — 모임 이름(없으면 PRIVATE) 반투명 타일
  const text = sanitizeWatermarkTitle(title) || PREVIEW_WATERMARK_TEXT_FALLBACK;
  ctx.save();
  ctx.translate(w / 2, h / 2);
  ctx.rotate(-Math.PI / 5); // 약 -36°
  ctx.font = '600 30px "Nanum Pen Script", sans-serif';
  ctx.fillStyle = "rgba(255,255,255,0.30)";
  ctx.textBaseline = "middle";
  const stepX = ctx.measureText(text).width + 80;
  const stepY = 150;
  for (let y = -1200; y <= 1200; y += stepY) {
    for (let x = -1600; x <= 1600; x += stepX) {
      ctx.fillText(text, x, y);
    }
  }
  ctx.restore();
  return canvas;
}

async function blobToBytes(blob: Blob): Promise<Uint8Array<ArrayBuffer>> {
  return new Uint8Array(await blob.arrayBuffer());
}

// 원본 → 워터마크(모임 이름) 풀사이즈(1600) 암호화 + 픽셀화/대각선워터마크 미리보기(800)
export async function processPlaceImage(
  file: File,
  title: string,
): Promise<ProcessedPlaceImage> {
  const bitmap = await createImageBitmap(file, {
    imageOrientation: "from-image",
  });
  try {
    await ensureWatermarkFonts();
    const fullCanvas = drawResized(bitmap, 1600, title);
    const previewCanvas = drawPixelatedPreview(bitmap, title);
    const [fullBlob, previewBlob, { key, keyB64 }] = await Promise.all([
      canvasToJpeg(fullCanvas, 0.85),
      canvasToJpeg(previewCanvas, 0.82),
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
