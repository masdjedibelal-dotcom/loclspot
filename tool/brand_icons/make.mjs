// Erzeugt alle dale-Logo-Dateien aus dem weichen „¡“ (Runde 11, Belal 15.12.).
// node tool/brand_icons/make.mjs  (aus dem Repo-Root)
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'node:fs';
const B = '#C8466E';
const UP = 'M20 34 C22.5 42 35 54 35 74 A15 15 0 0 1 5 74 C5 54 17.5 42 20 34 Z';
const gly = (c) => `<circle cx="20" cy="14" r="8" fill="${c}"/><path d="${UP}" fill="${c}" stroke="${c}" stroke-width="5" stroke-linejoin="round"/>`;
// Zeichen-Ausdehnung im 40x100-Raster: x 2.5–37.5, y 6–91.5
const place = (S, hFrac) => { const k = (S * hFrac) / 85.5; return `translate(${(S / 2 - 20 * k).toFixed(2)},${(S / 2 - 48.75 * k).toFixed(2)}) scale(${k.toFixed(4)})`; };
const svgGlyph112 = (c) => `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 112 112"><g transform="${place(112, 0.72)}">${gly(c)}</g></svg>`;
const icon = (S, bg, c, hFrac = 0.6, rx = 0) => `<svg xmlns="http://www.w3.org/2000/svg" width="${S}" height="${S}" viewBox="0 0 ${S} ${S}">${bg ? `<rect width="${S}" height="${S}" rx="${rx}" fill="${bg}"/>` : ''}<g transform="${place(S, hFrac)}">${gly(c)}</g></svg>`;
const w = (p, s) => { fs.writeFileSync(p, s); };
w('web/public/img/dale-glyph-beere.svg', svgGlyph112(B));
w('web/public/img/dale-glyph-weiss.svg', svgGlyph112('#FFFFFF'));
w('admin/src/favicon.svg', icon(64, B, '#FFFFFF', 0.66, 16));
const b = await chromium.launch();
const p = await b.newPage();
async function png(svg, S, out, transparent = false) {
  await p.setViewportSize({ width: S, height: S });
  await p.setContent(`<html><body style="margin:0;background:transparent">${svg.replace(/width="\d+" height="\d+"/, `width="${S}" height="${S}"`)}</body></html>`);
  await p.screenshot({ path: out, omitBackground: transparent, clip: { x: 0, y: 0, width: S, height: S } });
}
const ios = JSON.parse(fs.readFileSync('ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json', 'utf8')).images;
const done = new Set();
// Apple will für das 1024er-Icon keinen Alphakanal: danach mit PIL nach RGB wandeln (siehe README).
for (const i of ios) {
  if (done.has(i.filename)) continue; done.add(i.filename);
  const S = Math.round(parseFloat(i.size) * parseInt(i.scale));
  await png(icon(1024, B, '#FFFFFF'), S, 'ios/Runner/Assets.xcassets/AppIcon.appiconset/' + i.filename);
}
for (const [f, S] of [['LaunchImage.png', 256], ['LaunchImage@2x.png', 512], ['LaunchImage@3x.png', 768]])
  await png(icon(1024, null, B, 0.5), S, 'ios/Runner/Assets.xcassets/LaunchImage.imageset/' + f, true);
await png(svgGlyph112(B), 1024, 'assets/brand/dale-glyph-beere.png', true);
await png(svgGlyph112('#FFFFFF'), 1024, 'assets/brand/dale-glyph-weiss.png', true);
await png(icon(1024, B, '#FFFFFF', 0.66, 0), 64, 'web/public/img/favicon.png');
await png(icon(1024, B, '#FFFFFF'), 180, 'web/public/img/apple-touch-icon.png');
await b.close();
console.log('fertig');
