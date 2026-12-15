// Eigene Ortsfotos von Wikimedia Commons (Belal 15.12.): einmal laden, im
// Bucket spot-photos ablegen, in spots eintragen. Danach braucht die App für
// diesen Ort kein Google-Foto mehr. Ohne Google, ohne Claude.
//
// Weg je Ort: spots.wikidata (Q-Nummer aus OSM) -> Wikidata-Bild (P18)
// -> Commons-Datei mit Lizenz und Urheber -> Vorschaubild 960 px -> Bucket.
// Genommen werden nur Lizenzen, die eine Nutzung in der App erlauben
// (gemeinfrei, CC0, CC BY, CC BY-SA), nur Fotos (JPEG) ab 800 px Breite, kein starkes Hochformat.
//
// Aufruf von Hand über x-photos-secret, vom Cron über x-push-secret:
//   {"limit": 20}                 die nächsten 20 Orte ohne Foto
//   {"limit": 20, "dry": true}    nur zeigen, was gefunden würde
//   {"ids": ["<spot-uuid>"]}      bestimmte Orte (auch erneut)
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const SECRET_SHA256 = "5d4376f307d85bc6e26ad29922f2c11eeb1bfc6dcc07996d2c0fb29c51d45dc2";
const BUCKET = "spot-photos";
const WIDTH = 960;
// Wikimedia bittet um einen aussagekräftigen User-Agent. Über das Secret
// WIKIMEDIA_USER_AGENT lässt sich einer mit Kontakt setzen.
const UA = Deno.env.get("WIKIMEDIA_USER_AGENT") ?? "spot-photos/1.0 (edge function)";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

async function sha256(s: string) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const get = async (url: string) => {
  const r = await fetch(url, { headers: { "User-Agent": UA, "Accept-Encoding": "gzip" } });
  if (!r.ok) throw new Error(`${r.status} ${new URL(url).host}`);
  return r;
};

const strip = (html: string) =>
  html.replace(/<[^>]*>/g, " ").replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#0?39;/g, "'").replace(/&nbsp;/g, " ")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/\s+/g, " ").trim();

/** Lizenz erlaubt Nutzung und Zuschnitt in der App? Gibt den Kurznamen zurück. */
function license(meta: Record<string, { value?: string }>): string | null {
  const short = strip(meta.LicenseShortName?.value ?? "");
  const code = (meta.License?.value ?? "").toLowerCase();
  const all = `${short} ${code}`.toLowerCase();
  if (!short) return null;
  if (/\bnc\b|\bnd\b|-nc|-nd|fair use|non-?free|all rights/.test(all)) return null;
  if (/^cc0|^cc-zero|public domain|^pd\b|^pd-/.test(all) || code === "pd" || code === "cc0") return short;
  if (/^cc[ -]by([ -]sa)?[ -]\d/.test(short.toLowerCase())) return short;
  return null;
}

type Found = { file: string; thumb: string; page: string; credit: string; license: string };

/** Q-Nummern -> Bilddatei (P18), 50 je Aufruf. */
async function wikidataImages(qids: string[]): Promise<Map<string, string>> {
  const out = new Map<string, string>();
  for (let i = 0; i < qids.length; i += 50) {
    const ids = qids.slice(i, i + 50).join("|");
    const j = await (await get(`https://www.wikidata.org/w/api.php?action=wbgetentities&ids=${ids}&props=claims&format=json`)).json();
    for (const [q, e] of Object.entries<any>(j.entities ?? {})) {
      const claims: any[] = e?.claims?.P18 ?? [];
      const best = claims.find((c) => c.rank === "preferred") ?? claims.find((c) => c.rank !== "deprecated");
      const file = best?.mainsnak?.datavalue?.value;
      if (typeof file === "string" && file) out.set(q, file);
    }
  }
  return out;
}

/** Commons-Dateien -> Vorschau-URL, Lizenz, Urheber. Nur brauchbare Fotos. */
async function commonsInfo(files: string[]): Promise<Map<string, Found | string>> {
  const out = new Map<string, Found | string>();
  for (let i = 0; i < files.length; i += 25) {
    const chunk = files.slice(i, i + 25);
    const titles = chunk.map((f) => `File:${f}`).join("|");
    const url = "https://commons.wikimedia.org/w/api.php?action=query&format=json&prop=imageinfo" +
      `&iiprop=url|size|mime|extmetadata&iiurlwidth=${WIDTH}&iiextmetadatafilter=LicenseShortName|License|Artist|Credit` +
      `&titles=${encodeURIComponent(titles)}`;
    const j = await (await get(url)).json();
    // Die API normalisiert Titel (Unterstriche, Großschreibung): zurückführen.
    const back = new Map<string, string>();
    for (const f of chunk) back.set(`File:${f}`.replace(/_/g, " "), f);
    for (const n of j.query?.normalized ?? []) {
      const src = back.get(String(n.from).replace(/_/g, " "));
      if (src) back.set(n.to, src);
    }
    for (const p of Object.values<any>(j.query?.pages ?? {})) {
      const file = back.get(p.title);
      if (!file) continue;
      const ii = p.imageinfo?.[0];
      if (!ii) { out.set(file, "keine Datei"); continue; }
      if (ii.mime !== "image/jpeg") { out.set(file, `kein Foto (${ii.mime})`); continue; }
      if ((ii.width ?? 0) < 800) { out.set(file, "zu klein"); continue; }
      // Leichtes Hochformat geht (Kacheln schneiden mittig zu), Türme und Plakate nicht.
      if ((ii.height ?? 0) > (ii.width ?? 0) * 1.4) { out.set(file, "Hochformat"); continue; }
      const lic = license(ii.extmetadata ?? {});
      if (!lic) { out.set(file, `Lizenz passt nicht (${strip(ii.extmetadata?.LicenseShortName?.value ?? "unbekannt")})`); continue; }
      const artist = (strip(ii.extmetadata?.Artist?.value ?? "") || strip(ii.extmetadata?.Credit?.value ?? ""))
        .replace(/\(\s*(Website|talk|Diskussion|Talk)\s*\)/g, "").replace(/\s+/g, " ").replace(/\(\s+/g, "(").replace(/\s+\)/g, ")").trim();
      const pd = /public domain|^pd|cc0/i.test(lic);
      if (!artist && !pd) { out.set(file, "kein Urheber"); continue; }
      out.set(file, {
        file, thumb: ii.thumburl ?? ii.url, page: ii.descriptionurl,
        credit: (artist || "Wikimedia Commons").slice(0, 120), license: lic.slice(0, 40),
      });
    }
  }
  return out;
}

Deno.serve(async (req) => {
  const given = req.headers.get("x-photos-secret") ?? "";
  let allowed = !!given && (await sha256(given)) === SECRET_SHA256;
  // Der Cron (spot_photos_cron) weist sich wie bei events-sync über x-push-secret aus.
  const hook = req.headers.get("x-push-secret") ?? "";
  if (!allowed && hook) allowed = (await db.rpc("push_hook_ok", { s: hook })).data === true;
  if (!allowed) return Response.json({ error: "nicht erlaubt" }, { status: 401 });
  let body: { limit?: number; dry?: boolean; ids?: string[] } = {};
  try { body = await req.json(); } catch { /* leer */ }
  const limit = Math.max(1, Math.min(Number(body.limit) || 20, 60));
  const dry = body.dry === true;

  let q = db.from("spots").select("id,name,wikidata,photo_source").not("wikidata", "is", null);
  if (Array.isArray(body.ids) && body.ids.length) q = q.in("id", body.ids.slice(0, 60));
  else {
    // Noch nie angesehen oder vor über 30 Tagen (vielleicht gibt es inzwischen ein Bild).
    const stale = new Date(Date.now() - 30 * 86400_000).toISOString();
    q = q.is("photo_url", null).eq("hidden", false).or(`photo_checked_at.is.null,photo_checked_at.lt.${stale}`)
      .order("photo_checked_at", { ascending: true, nullsFirst: true }).limit(limit);
  }
  const { data: spots, error } = await q;
  if (error) return Response.json({ error: error.message }, { status: 500 });
  const todo = (spots ?? []).filter((s) => s.photo_source !== "dale" && /^Q\d+$/.test(s.wikidata ?? ""));
  if (!todo.length) return Response.json({ done: true, checked: 0 });

  const result: Record<string, unknown>[] = [];
  try {
    const qids = [...new Set(todo.map((s) => s.wikidata as string))];
    const images = await wikidataImages(qids);
    const infos = await commonsInfo([...new Set(images.values())]);
    const stored = new Map<string, string>(); // Q-Nummer -> öffentliche URL
    const now = new Date().toISOString();

    for (const s of todo) {
      const file = images.get(s.wikidata);
      const info = file ? infos.get(file) : undefined;
      if (!file || !info || typeof info === "string") {
        result.push({ name: s.name, q: s.wikidata, skip: !file ? "kein Bild in Wikidata" : (info ?? "nicht gefunden") });
        if (!dry) await db.from("spots").update({ photo_checked_at: now }).eq("id", s.id);
        continue;
      }
      if (dry) { result.push({ name: s.name, q: s.wikidata, credit: info.credit, license: info.license, thumb: info.thumb }); continue; }
      try {
        let url = stored.get(s.wikidata);
        if (!url) {
          const img = await get(info.thumb);
          const bytes = new Uint8Array(await img.arrayBuffer());
          if (bytes.length < 5000 || bytes.length > 2_000_000) throw new Error(`Größe ${bytes.length}`);
          const path = `${s.wikidata}.jpg`;
          const up = await db.storage.from(BUCKET).upload(path, bytes, { contentType: "image/jpeg", upsert: true, cacheControl: "31536000" });
          if (up.error) throw new Error(up.error.message);
          url = db.storage.from(BUCKET).getPublicUrl(path).data.publicUrl;
          stored.set(s.wikidata, url);
        }
        const { error: e } = await db.from("spots").update({
          photo_url: url, photo_credit: info.credit, photo_license: info.license, photo_page: info.page,
          photo_source: "commons", photo_checked_at: now,
        }).eq("id", s.id);
        if (e) throw new Error(e.message);
        result.push({ name: s.name, q: s.wikidata, ok: true, credit: info.credit, license: info.license });
      } catch (e) {
        result.push({ name: s.name, q: s.wikidata, error: String((e as Error).message ?? e) });
        await db.from("spots").update({ photo_checked_at: now }).eq("id", s.id);
      }
    }
  } catch (e) {
    return Response.json({ error: String((e as Error).message ?? e), result }, { status: 502 });
  }
  const ok = result.filter((r) => r.ok).length;
  return Response.json({ checked: todo.length, stored: ok, skipped: result.filter((r) => r.skip).length, failed: result.filter((r) => r.error).length, dry, result });
});
