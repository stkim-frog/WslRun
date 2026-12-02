// 서버(sharp)용 워터마크 SVG 생성 — opentype.js로 텍스트를 벡터 path로 변환.
// librsvg는 커스텀 폰트/@font-face를 지원하지 않으므로 path 임베딩 방식.
// GSUB/BiDi shaping은 opentype.js 미지원 lookup에서 크래시 → charToGlyphIndex(cmap) 직접 매핑.
// 한글 완성형·라틴 텍스트에는 glyph 단위 배치로 충분.
// 클라이언트 캔버스(e2ee.ts)·앱(TextPainter)과 동일한 WM_LAYOUT 규격 사용.
import opentype from "opentype.js";
import {
  WATERMARK_REF_HEIGHT,
  WATERMARK_REF_WIDTH,
  WM_LAYOUT,
  sanitizeWatermarkTitle,
} from "./watermark";
import {
  GREAT_VIBES_TTF_BASE64,
  NANUM_PEN_TTF_BASE64,
} from "./watermark-fonts";

let fontsPromise: Promise<{ script: opentype.Font; pen: opentype.Font }> | null = null;

function loadFonts() {
  fontsPromise ??= (async () => {
    const parse = (b64: string) => {
      const bin = atob(b64);
      const bytes = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
      return opentype.parse(bytes.buffer as ArrayBuffer);
    };
    return {
      script: parse(GREAT_VIBES_TTF_BASE64),
      pen: parse(NANUM_PEN_TTF_BASE64),
    };
  })();
  return fontsPromise;
}

// cmap 직접 매핑 — shaping 없이 글자→glyph index 배열
function glyphIndices(font: opentype.Font, text: string): number[] {
  const out: number[] = [];
  for (const ch of text) out.push(font.charToGlyphIndex(ch));
  return out;
}

function advanceWidth(font: opentype.Font, text: string, size: number): number {
  const scale = size / font.unitsPerEm;
  let w = 0;
  for (const gi of glyphIndices(font, text)) {
    w += (font.glyphs.get(gi).advanceWidth ?? 0) * scale;
  }
  return w;
}

// anchor 위치에 맞춰 x 계산 후 glyph path 결합
function anchoredPath(
  font: opentype.Font,
  text: string,
  size: number,
  anchorX: number,
  baselineY: number,
  anchor: "middle" | "end",
): string {
  const adv = advanceWidth(font, text, size);
  const x = anchor === "middle" ? anchorX - adv / 2 : anchorX - adv;
  let cx = x;
  let d = "";
  for (const gi of glyphIndices(font, text)) {
    const glyph = font.glyphs.get(gi);
    d += glyph.getPath(cx, baselineY, size).toPathData(2);
    cx += (glyph.advanceWidth ?? 0) * (size / font.unitsPerEm);
  }
  return d;
}

function penSize(font: opentype.Font, title: string): number {
  const L = WM_LAYOUT;
  const wAtMax = advanceWidth(font, title, L.penMaxSize);
  if (wAtMax <= L.penMaxWidth) return L.penMaxSize;
  return Math.max(L.penMinSize, Math.floor((L.penMaxSize * L.penMaxWidth) / wAtMax));
}

// 800x240 투명 SVG — "PHOTOGRAPH"(중앙 상단) + 모임 이름(우측 하단) + 그림자
export async function buildWatermarkSvg(title: string): Promise<string> {
  const { script, pen } = await loadFonts();
  const L = WM_LAYOUT;
  const t = sanitizeWatermarkTitle(title);
  const size = penSize(pen, t);

  const scriptD = anchoredPath(
    script, "PHOTOGRAPH", L.scriptSize, L.scriptCenterX, L.scriptBaselineY, "middle",
  );
  const penD = anchoredPath(pen, t, size, L.penRightX, L.penBaselineY, "end");

  return `<svg xmlns="http://www.w3.org/2000/svg" width="${WATERMARK_REF_WIDTH}" height="${WATERMARK_REF_HEIGHT}" viewBox="0 0 ${WATERMARK_REF_WIDTH} ${WATERMARK_REF_HEIGHT}">
<g>
<path d="${scriptD}" transform="translate(1.5 2)" fill="#000000" fill-opacity="0.28"/>
<path d="${scriptD}" fill="#ffffff" fill-opacity="0.8"/>
<path d="${penD}" transform="translate(1.5 2)" fill="#000000" fill-opacity="0.3"/>
<path d="${penD}" fill="#ffffff" fill-opacity="0.82"/>
</g>
</svg>`;
}
