// 장소 사진 시그니처 워터마크 — "PHOTOGRAPH"(Great Vibes) + 모임 이름(Nanum Pen Script)
// ref 800x240 좌표계, 이미지 우하단 기준. 서버(sharp SVG)/클라이언트(canvas)/앱(TextPainter) 공통 규격.
export const WATERMARK_REF_WIDTH = 800;
export const WATERMARK_REF_HEIGHT = 240;

export const WM_SCRIPT_FONT = "Great Vibes";
export const WM_PEN_FONT = "Nanum Pen Script";

// ref 좌표 레이아웃 (오버레이 좌상단 기준, baseline y)
export const WM_LAYOUT = {
  scriptSize: 46,
  scriptBaselineY: 100,
  scriptCenterX: 400,
  penMaxSize: 52,
  penMinSize: 20,
  penMaxWidth: 540,
  penRightX: 752,
  penBaselineY: 170,
  titleMaxChars: 24,
} as const;

// 워터마크용 제목 정규화 — 공백 정리 + 길이 제한
export function sanitizeWatermarkTitle(title: string): string {
  const t = title.replace(/\s+/g, " ").trim();
  const chars = [...t];
  if (chars.length <= WM_LAYOUT.titleMaxChars) return t;
  return chars.slice(0, WM_LAYOUT.titleMaxChars - 1).join("") + "…";
}

// 서버 SVG용 텍스트 폭 추정(em 단위) — 한글/전각 ≈1.0, 라틴 등 ≈0.55
const WIDE_CHAR = /[\u1100-\u11FF\u2E80-\u9FFF\uAC00-\uD7AF\uF900-\uFAFF\uFE30-\uFE4F\uFF00-\uFFEF]/u;
export function estimateEmWidth(s: string): number {
  let w = 0;
  for (const ch of s) {
    w += WIDE_CHAR.test(ch) ? 1.0 : ch === " " ? 0.3 : 0.55;
  }
  return w;
}

// 제목 길이에 맞춰 폰트 크기 결정 (maxWidth 안에 들어가는 최대 크기) — 초기 추정치.
// 클라이언트는 ctx.measureText로 정밀 보정, 서버는 opentype.js getAdvanceWidth 사용.
export function penFontSize(title: string): number {
  const em = estimateEmWidth(title);
  if (em <= 0) return WM_LAYOUT.penMinSize;
  const fit = Math.floor(WM_LAYOUT.penMaxWidth / em);
  return Math.max(WM_LAYOUT.penMinSize, Math.min(WM_LAYOUT.penMaxSize, fit));
}
