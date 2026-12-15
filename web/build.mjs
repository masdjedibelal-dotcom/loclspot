// Baut die Seite nach dist/: kopiert public/, setzt Domain und Bausteine ein.
// Netlify setzt URL automatisch auf die Hauptdomain der Seite.
import { cpSync, readFileSync, writeFileSync, readdirSync, statSync, rmSync } from "node:fs";
import { join } from "node:path";

const site = (process.env.SITE_URL || process.env.URL || "https://dale.example").replace(/\/$/, "");
const support = process.env.SUPPORT_EMAIL || "hallo@daleapp.de";
const parts = Object.fromEntries(["head", "header", "footer"].map((n) => [n, readFileSync(`partials/${n}.html`, "utf8")]));

rmSync("dist", { recursive: true, force: true });
cpSync("public", "dist", { recursive: true });

// Profilbilder für die Landingpage: KI-generierte Gesichter (StyleGAN, gemeinfrei, keine echten Personen)
// aus dem Supabase-Speicher. Klappt der Download nicht, nimmt die Seite ein neutrales Bild.
const FACES = "https://udawplxnzxhichyrjtii.supabase.co/storage/v1/object/public/avatars/demo-faces/";
const PEOPLE = { lena: "9ntwey53.jpg", mia: "2ufqcvbf.jpg", ravi: "byi3up8a.jpg", ama: "1m8250hd.jpg", jonas: "ah5l5jlj.png", sarah: "4kzn47v0.jpg", elena: "2qaikvig.jpg" };
await Promise.all(Object.entries(PEOPLE).map(async ([name, file]) => {
  const to = `dist/img/people/${name}.jpg`;
  try {
    const r = await fetch(FACES + file, { signal: AbortSignal.timeout(8000) });
    if (!r.ok) throw new Error(String(r.status));
    writeFileSync(to, Buffer.from(await r.arrayBuffer()));
  } catch (e) {
    cpSync("public/img/people/_fallback.jpg", to);
    console.warn(`Bild ${name} nicht geladen (${e.message}), nehme Platzhalter`);
  }
}));

// Bildnachweise: Urheber und Lizenz live von Wikimedia Commons (beim Build).
const credits = JSON.parse(readFileSync("bildnachweise.json", "utf8"));
const esc = (t) => String(t ?? "").replace(/<[^>]*>/g, "").replace(/&/g, "&amp;").replace(/</g, "&lt;").trim();
let meta = {};
try {
  const titles = credits.map((c) => "File:" + c.file).join("|");
  const api = "https://commons.wikimedia.org/w/api.php?action=query&format=json&prop=imageinfo&iiprop=extmetadata&iiextmetadatafilter=Artist|LicenseShortName|LicenseUrl&titles=" + encodeURIComponent(titles);
  const r = await fetch(api, { signal: AbortSignal.timeout(10000), headers: { "User-Agent": "dale-website-build/1.0" } });
  const j = await r.json();
  const norm = Object.fromEntries((j.query.normalized ?? []).map((n) => [n.to, n.from]));
  for (const p of Object.values(j.query.pages)) {
    const m = p.imageinfo?.[0]?.extmetadata ?? {};
    meta[(norm[p.title] ?? p.title).replace(/^File:/, "").replaceAll(" ", "_")] = { artist: esc(m.Artist?.value), license: esc(m.LicenseShortName?.value), url: m.LicenseUrl?.value };
  }
} catch (e) {
  console.warn(`Bildnachweise: Commons nicht erreichbar (${e.message}), nur Links`);
}
const creditsHtml = "<ul class=\"credits\">" + credits.map((c) => {
  const m = meta[c.file] ?? {};
  const page = "https://commons.wikimedia.org/wiki/File:" + encodeURIComponent(c.file);
  const lic = m.license ? (m.url ? `<a href="${m.url}" rel="license noopener">${m.license}</a>` : m.license) : "Lizenz siehe Quelle";
  return `<li><strong>${esc(c.file.replace(/\.[a-z]+$/i, "").replaceAll("_", " "))}</strong> (${esc(c.use)})<br>Foto: ${m.artist || "siehe Quelle"} · ${lic} · <a href="${page}" rel="noopener">Wikimedia Commons</a></li>`;
}).join("") + "</ul>";

// Fotos von Orten in der App (Wikimedia Commons, in der Datenbank gespeichert):
// Ort, Urheber, Lizenz und Quelle kommen beim Build aus Supabase. Der Schlüssel
// ist der öffentliche (derselbe wie in der Teilen-Funktion).
let spotCreditsHtml = "";
try {
  const key = process.env.SUPABASE_ANON_KEY ||
    readFileSync("netlify/edge-functions/share/index.ts", "utf8").match(/"(eyJ[\w.-]+)"/)?.[1];
  const r = await fetch("https://udawplxnzxhichyrjtii.supabase.co/rest/v1/rpc/spot_photo_credits", {
    method: "POST", signal: AbortSignal.timeout(10000), body: "{}",
    headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
  });
  if (!r.ok) throw new Error(String(r.status));
  const rows = await r.json();
  const safe = (u) => (/^https:\/\/commons\.wikimedia\.org\//.test(u ?? "") ? esc(u).replaceAll('"', "%22") : null);
  spotCreditsHtml = "<ul class=\"credits\">" + rows.map((c) => {
    const page = safe(c.page);
    const src = page ? `<a href="${page}" rel="noopener">Wikimedia Commons</a>` : "Wikimedia Commons";
    return `<li><strong>${esc(c.name)}</strong><br>Foto: ${esc(c.credit) || "siehe Quelle"} · ${esc(c.license) || "Lizenz siehe Quelle"} · ${src}</li>`;
  }).join("") + "</ul>";
  console.log(`Bildnachweise: ${rows.length} Ortsfotos`);
} catch (e) {
  console.warn(`Bildnachweise: Ortsfotos nicht geladen (${e.message})`);
  spotCreditsHtml = "<p>Die Liste der Ortsfotos ist gerade nicht verfügbar. In der App steht der Nachweis am Ende jeder Ortsseite.</p>";
}

const fill = (s) => s
  .replaceAll("<!--#credits-->", creditsHtml)
  .replaceAll("<!--#spot-credits-->", spotCreditsHtml)
  .replaceAll("<!--#head-->", parts.head)
  .replaceAll("<!--#header-->", parts.header)
  .replaceAll("<!--#footer-->", parts.footer)
  .replaceAll("__SITE_URL__", site)
  .replaceAll("__SUPPORT_EMAIL__", support);

const walk = (dir) => {
  for (const f of readdirSync(dir)) {
    const p = join(dir, f);
    if (statSync(p).isDirectory()) walk(p);
    else if (/\.(html|json|txt|xml)$/.test(f) || f === "apple-app-site-association") writeFileSync(p, fill(readFileSync(p, "utf8")));
  }
};
walk("dist");
// Bausteine auch für die Edge Function (Teilen-Seiten).
writeFileSync("netlify/edge-functions/share/partials.json", JSON.stringify({ header: parts.header, footer: fill(parts.footer), head: parts.head }));
console.log(`dale-Website gebaut für ${site}`);
