// Genera las fuentes bitmap del juego (BMFont .fnt + .png) a partir de las fuentes de pixelfx.
// Uso: PIXELFX=/ruta/a/pixelfx node tools/build_font.mjs assets/font
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const root = process.env.PIXELFX;
if (!root) throw new Error("define PIXELFX con la ruta del checkout de patch-gg/pixelfx");
const { FONTS } = await import(pathToFileURL(join(root, "src/core/font.js")));
const { encodePNG } = await import(pathToFileURL(join(root, "tools/lib/png.mjs")));
const out = process.argv[2] ?? "assets/font";
mkdirSync(out, { recursive: true });

for (const [name, F] of Object.entries(FONTS)) {
  const chars = Object.keys(F.glyphs);
  const cell = Math.max(...chars.map((c) => F.glyphs[c].w)) + 2;
  const cols = 16, rows = Math.ceil(chars.length / cols);
  const W = cols * cell, H = rows * (F.h + 2);
  const rgba = new Uint8Array(W * H * 4);
  const lines = [];
  const place = (ch, i) => {
    const g = F.glyphs[ch];
    const cx = (i % cols) * cell, cy = Math.floor(i / cols) * (F.h + 2);
    for (let r = 0; r < F.h; r++) for (let c = 0; c < g.w; c++) if (g.rows[r][c]) {
      const k = ((cy + r) * W + cx + c) * 4;
      rgba[k] = rgba[k + 1] = rgba[k + 2] = rgba[k + 3] = 255;
    }
    return { x: cx, y: cy, w: g.w, h: F.h, adv: g.w + F.gap };
  };
  const rec = [];
  chars.forEach((ch, i) => rec.push([ch, place(ch, i)]));
  const glyphLines = [];
  const emit = (code, g) =>
    glyphLines.push(`char id=${code} x=${g.x} y=${g.y} width=${g.w} height=${g.h} xoffset=0 yoffset=1 xadvance=${g.adv} page=0 chnl=15`);
  for (const [ch, g] of rec) {
    emit(ch.codePointAt(0), g);
    const lower = ch.toLowerCase();
    if (lower !== ch) emit(lower.codePointAt(0), g); // las minusculas reutilizan las mayusculas
  }
  emit(32, { x: 0, y: 0, w: 0, h: 0, adv: F.space + F.gap });
  const lineH = F.h + 3;
  const fnt = [
    `info face="${name}" size=${F.h} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=0,0`,
    `common lineHeight=${lineH} base=${F.h + 1} scaleW=${W} scaleH=${H} pages=1 packed=0`,
    `page id=0 file="${name}.png"`,
    `chars count=${glyphLines.length}`,
    ...glyphLines,
  ].join("\n") + "\n";
  writeFileSync(join(out, `${name}.png`), encodePNG(W, H, rgba));
  writeFileSync(join(out, `${name}.fnt`), fnt);
  console.log(`${name}: ${chars.length} glifos -> ${out}/${name}.fnt`);
}
