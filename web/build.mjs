// Baut die Seite nach dist/: kopiert public/, setzt Domain und Bausteine ein.
// Netlify setzt URL automatisch auf die Hauptdomain der Seite.
import { cpSync, readFileSync, writeFileSync, readdirSync, statSync, rmSync } from "node:fs";
import { join } from "node:path";

const site = (process.env.SITE_URL || process.env.URL || "https://dale.example").replace(/\/$/, "");
const support = process.env.SUPPORT_EMAIL || "hallo@dale.example";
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

const fill = (s) => s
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
