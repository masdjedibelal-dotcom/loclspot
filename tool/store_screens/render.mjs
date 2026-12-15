// Store-Screenshots rendern: node render.mjs <roh-ordner> <ausgabe-ordner>
import { createRequire } from 'module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'fs'; import path from 'path'; import { fileURLToPath } from 'url';
const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '../..');
const [raw, out] = process.argv.slice(2);
const screens = JSON.parse(fs.readFileSync(path.join(here, 'screens.json'), 'utf8'));
const tpl = fs.readFileSync(path.join(here, 'template.html'), 'utf8');
const sizes = { '6.9': [1320, 2868], '6.5': [1284, 2778], '6.3': [1206, 2622] };
const uri = p => 'file://' + p;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1320, height: 2868 }, deviceScaleFactor: 1 });
const base = path.join(out, 'master'); fs.mkdirSync(base, { recursive: true });
for (const s of screens) {
  const rawPath = path.join(raw, s.raw);
  const shot = fs.existsSync(rawPath)
    ? `<div class="isl"></div><img class="shot" src="${uri(rawPath)}">`
    : `<div class="ph">Simulator-Bild folgt<br><span style="font-weight:600;font-size:40px">${s.hint}</span></div>`;
  const html = tpl.replaceAll('FONTS', uri(path.join(repo, 'web/public/fonts')))
    .replace('SHOT', shot).replace('BG', s.bg).replace('TITLE', s.title).replace('<p>SUB</p>', s.sub ? `<p>${s.sub}</p>` : '')
    .replace('KICK', s.kicker ? `<div class="kick"><img src="${uri(path.join(repo, 'web/public/img/dale-glyph-beere.svg'))}">dale</div>` : '')
    .replace('ICON', s.kicker ? '' : `<img class="ic" src="${uri(path.join(repo, 'web/public/icons', s.icon + '.svg'))}">`);
  const tmp = path.join(base, s.id + '.html'); fs.writeFileSync(tmp, html);
  await page.goto(uri(tmp)); await page.evaluate(() => document.fonts.ready); await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(base, s.id + '.png') }); fs.unlinkSync(tmp);
}
await browser.close();
console.log('master fertig');
