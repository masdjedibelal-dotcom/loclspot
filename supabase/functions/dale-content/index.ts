// dale-content: Start-Listen und -Gruppen vom Konto "dale" prüfen und (nur auf Belals Wort) einspielen.
// Nur mit Header x-demo-secret (gleiches Geheimnis wie demo, geprüft über SHA-256).
// Inhalte im Body: {"lists":[...],"groups":[...]} (aus content.ts). {"probe":["Suchtext", …]} prüft nur Suchtexte.
// {"action":"check"}  Probelauf: jeder Ort über Google prüfen, Titelbilder für Gruppen suchen. Schreibt nichts.
// {"action":"write","what":"lists"|"groups"|"all"}  einspielen (nur auf Belals Wort).
// {"research":[{"key","q","type"?,"pages"?}]}  Einmal-Recherche (Belal 15.12.): Text Search in ganz München
//   (Rechteck Stadtgebiet), bis 3 Seiten à 20. Schreibt nichts, Sterne nur für die Auswahl.
// {"photos":["places/…/photos/…"]}  kurzlebige Bild-Links für die Vorschau (Titelbilder prüfen), nichts gespeichert.
// {"osmcheck":{"limit":100}}  Reparatur (Belal 15.12.): Google-Spots, die osm_apply nur über Nähe mit OSM
//   verknüpft hat, prüfen. Kostenlose Text Search (nur IDs) nach dem OSM-Namen rund um den Ort: ist die eigene
//   place_id unter den Treffern, bleibt die Verknüpfung. Sonst lösen und Kategorie/Lage aus Google (Essentials).
//   Fortschritt in Tabelle _osm_check (nach Abschluss löschen).
import { createClient } from "npm:@supabase/supabase-js@2";
import { category } from "./cats.ts";
import { budget, flush, meter } from "../_shared/budget.ts";
// Typen wie in content.ts (dort stehen die Inhalte als Quelle).
// id: feste Google-place_id aus der Recherche (dann nur Details prüfen statt suchen).
type Place = { q: string; note: string; name: string; id?: string };
// renamedFrom: bisheriger Titel, wenn eine bestehende dale-Liste umbenannt wird.
type CList = { renamedFrom?: string; title: string; emoji: string; description: string; fresh?: boolean; region?: boolean; expires?: string; places: Place[] };
type Group = { name: string; about: string; category: string; women_only?: boolean; cover: string };

const SECRET_SHA256 = "1853170d0c4ff26e7587b9365754339779eab57366234be95fd6238127bcc5fa";
const RATED = new Set(["cafe", "food", "bar", "nightlife"]);

async function lookup(q: string, region: boolean) {
  const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!,
      "X-Goog-FieldMask": "places.id,places.displayName,places.formattedAddress,places.location,places.primaryType,places.types,places.rating,places.userRatingCount,places.businessStatus",
    },
    body: JSON.stringify({
      textQuery: region || q.includes("München") ? q : `${q} München`, languageCode: "de", maxResultCount: 1,
      locationBias: { circle: { center: { latitude: 48.137, longitude: 11.575 }, radius: region ? 50000 : 20000 } },
    }),
  });
  return (await res.json()).places?.[0] ?? null;
}

// Stadtgebiet München (wie tool/osm: bbox 48.061-48.248 / 11.36-11.723).
const MUC = { low: { latitude: 48.061, longitude: 11.36 }, high: { latitude: 48.248, longitude: 11.723 } };
const RESEARCH_MASK = "places.id,places.displayName,places.formattedAddress,places.location,places.primaryType,places.types," +
  "places.rating,places.userRatingCount,places.businessStatus,places.photos,nextPageToken";

async function research(qs: { key: string; q: string; type?: string; pages?: number }[]) {
  const out: Record<string, any[]> = {};
  for (const r of qs) {
    let token: string | undefined;
    const rows = out[r.key] ?? [];
    for (let page = 0; page < Math.min(r.pages ?? 3, 3); page++) {
      const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
        method: "POST",
        headers: { "Content-Type": "application/json", "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!, "X-Goog-FieldMask": RESEARCH_MASK },
        body: JSON.stringify({ textQuery: r.q, languageCode: "de", pageSize: 20, locationRestriction: { rectangle: MUC },
          ...(r.type ? { includedType: r.type, strictTypeFiltering: true } : {}), ...(token ? { pageToken: token } : {}) }),
      });
      const j = await res.json();
      if (j.error) { rows.push({ error: j.error.message, q: r.q }); break; }
      for (const g of j.places ?? []) {
        rows.push({ id: g.id, q: r.q, name: g.displayName?.text, address: g.formattedAddress, lat: g.location?.latitude, lng: g.location?.longitude,
          type: g.primaryType, types: g.types, rating: g.rating, count: g.userRatingCount, status: g.businessStatus,
          photos: (g.photos ?? []).slice(0, 4).map((p: any) => p.name) });
      }
      token = j.nextPageToken;
      if (!token) break;
      await new Promise((ok) => setTimeout(ok, 1500));
    }
    out[r.key] = rows;
  }
  return out;
}

async function photoUris(names: string[]) {
  const out: Record<string, string | null> = {};
  for (const n of names.slice(0, 150)) {
    try {
      const r = await fetch(`https://places.googleapis.com/v1/${n}/media?maxWidthPx=480&skipHttpRedirect=true&key=${Deno.env.get("GOOGLE_PLACES_KEY")}`);
      out[n] = r.ok ? (await r.json()).photoUri ?? null : null;
    } catch (_) { out[n] = null; }
  }
  return out;
}

async function idsNear(q: string, lat: number, lng: number): Promise<string[] | null> {
  const d = 0.0015;
  const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!, "X-Goog-FieldMask": "places.id" },
    body: JSON.stringify({ textQuery: q, pageSize: 5, locationRestriction: { rectangle: {
      low: { latitude: lat - d, longitude: lng - d * 1.5 }, high: { latitude: lat + d, longitude: lng + d * 1.5 } } } }),
  });
  const j = await res.json();
  if (!res.ok || j.error) return null;
  return (j.places ?? []).map((p: any) => p.id);
}

async function osmCheck(db: any, limit: number, dry = false) {
  const { data: done } = await db.from("_osm_check").select("spot_id").limit(5000);
  const skip = new Set((done ?? []).map((r: any) => r.spot_id));
  const { data: rows } = await db.from("spots").select("id,google_place_id,name,lat,lng")
    .not("osm_id", "is", null).not("google_place_id", "is", null).limit(2000);
  const todo = (rows ?? []).filter((r: any) => !skip.has(r.id)).slice(0, limit);
  const out = { checked: 0, kept: 0, unlinked: 0, failed: 0, left: (rows ?? []).filter((r: any) => !skip.has(r.id)).length - Math.min(limit, todo.length), samples: [] as any[] };
  for (let i = 0; i < todo.length; i += 5) {
    await Promise.all(todo.slice(i, i + 5).map(async (s: any) => {
      const ids = await idsNear(s.name, s.lat, s.lng);
      if (!ids) { out.failed++; return; }
      out.checked++;
      if (dry) { out.samples.push({ osm: s.name, ok: ids.includes(s.google_place_id), hits: ids.length }); return; }
      if (ids.includes(s.google_place_id)) {
        out.kept++;
        await db.from("_osm_check").insert({ spot_id: s.id, ok: true });
        return;
      }
      const r = await fetch(`https://places.googleapis.com/v1/places/${s.google_place_id}`, {
        headers: { "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!, "X-Goog-FieldMask": "location,types" } });
      const g = r.ok ? await r.json() : null;
      const fix: any = { osm_id: null, name: null, kind: null, kind_label: null, address: null, district: null,
        opening_hours: null, website: null, fame: 0, chain: false, osm_synced_at: null };
      if (g?.location) Object.assign(fix, { lat: g.location.latitude, lng: g.location.longitude, location_cached_at: new Date().toISOString() });
      if (g?.types) fix.category = category(undefined, g.types);
      await db.from("spots").update(fix).eq("id", s.id);
      await db.from("_osm_check").insert({ spot_id: s.id, ok: false, osm_name: s.name, category: fix.category ?? null });
      out.unlinked++;
      if (out.samples.length < 15) out.samples.push(s.name);
    }));
  }
  return out;
}

function norm(s: string) {
  return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/ß/g, "ss").replace(/[^a-z0-9 ]/g, " ");
}
/** Grob gleicher Name: einer enthält den anderen oder ein gemeinsames Wort ab 4 Buchstaben. */
export function sameName(a?: string | null, b?: string | null) {
  if (!a || !b) return false;
  const x = norm(a), y = norm(b);
  if (x.replace(/ /g, "").includes(y.replace(/ /g, "")) || y.replace(/ /g, "").includes(x.replace(/ /g, ""))) return true;
  const stop = new Set(["cafe", "restaurant", "munchen", "munich", "bar", "kaffee", "coffee", "the", "und", "bistro", "pizzeria", "trattoria", "ramen"]);
  const wy = new Set(y.split(" ").filter((w) => w.length >= 4 && !stop.has(w)));
  return x.split(" ").some((w) => w.length >= 4 && !stop.has(w) && wy.has(w));
}

async function byId(id: string) {
  const res = await fetch(`https://places.googleapis.com/v1/places/${id}?languageCode=de`, {
    headers: { "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!,
      "X-Goog-FieldMask": "id,displayName,formattedAddress,location,primaryType,types,rating,userRatingCount,businessStatus" },
  });
  const j = await res.json();
  return j.id ? j : null;
}

async function checkLists(LISTS: CList[]) {
  const cache = new Map<string, any>();
  const out: { list: CList; rows: { p: Place; g: any; ok: boolean; why: string }[] }[] = [];
  for (const l of LISTS) {
    const rows = [];
    for (const p of l.places) {
      const key = p.id ?? p.q;
      const g = cache.has(key) ? cache.get(key) : p.id ? await byId(p.id) : await lookup(p.q, !!l.region);
      cache.set(key, g);
      let ok = !!g, why = g ? "" : "nicht gefunden";
      if (g && !l.region && !/München|8[01]\d{3}/.test(g.formattedAddress ?? "")) { ok = false; why = `nicht in München: ${g.formattedAddress}`; }
      else if (g) {
        const cat = category(g.primaryType, g.types ?? []);
        const min = l.fresh ? 50 : 150;
        // Biergärten schließen im Winter vorübergehend: das ist kein Grund, sie rauszulassen.
        const seasonal = g.businessStatus === "CLOSED_TEMPORARILY" && (g.primaryType === "beer_garden" || (g.types ?? []).includes("beer_garden"));
        if (g.businessStatus && g.businessStatus !== "OPERATIONAL" && !seasonal) { ok = false; why = g.businessStatus; }
        else if (RATED.has(cat) && (g.rating ?? 0) < 4.3) { ok = false; why = `Bewertung ${g.rating}`; }
        else if (RATED.has(cat) && (g.userRatingCount ?? 0) < min) { ok = false; why = `nur ${g.userRatingCount} Bewertungen`; }
      }
      rows.push({ p, g, ok, why });
    }
    out.push({ list: l, rows });
  }
  return out;
}

async function cover(q: string): Promise<{ url: string; title: string } | null> {
  try {
  const u = new URL("https://commons.wikimedia.org/w/api.php");
  for (const [k, v] of Object.entries({ action: "query", generator: "search", gsrsearch: `${q} filetype:bitmap`, gsrnamespace: "6",
    gsrlimit: "8", prop: "imageinfo", iiprop: "url|size", iiurlwidth: "1200", format: "json" })) u.searchParams.set(k, v);
  const r = await fetch(u, { headers: { "User-Agent": "dale-content/1.0" } });
  const pages = Object.values((await r.json()).query?.pages ?? {}) as any[];
  pages.sort((a, b) => (a.index ?? 0) - (b.index ?? 0));
  for (const p of pages) {
    const ii = p.imageinfo?.[0];
    if (ii?.thumburl && (ii.width ?? 0) >= 1000 && (ii.width ?? 0) > (ii.height ?? 0)) return { url: ii.thumburl, title: p.title };
  }
  } catch (_) { /* Titelbild ist optional */ }
  return null;
}

Deno.serve(async (req) => {
  const given = new TextEncoder().encode(req.headers.get("x-demo-secret") ?? "");
  const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", given))).map((b) => b.toString(16).padStart(2, "0")).join("");
  if (hash !== SECRET_SHA256) return new Response("forbidden", { status: 403 });
  const body = await req.json().catch(() => ({}));
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  meter(db);
  try {
    // Inhalte kommen im Aufruf mit (Quelle: content.ts, per tool/dale_content_body.mjs erzeugt).
    const LISTS: CList[] = body.lists ?? [];
    const GROUPS: Group[] = body.groups ?? [];
    if (Array.isArray(body.research) || Array.isArray(body.photos)) {
      if ((await budget(db)).google !== "ok") return Response.json({ error: "Google-Budget nicht ok" }, { status: 429 });
      const res = Array.isArray(body.research) ? { research: await research(body.research) } : { photos: await photoUris(body.photos) };
      await flush();
      return Response.json(res);
    }
    if (body.osmcheck) {
      if ((await budget(db)).google !== "ok") return Response.json({ error: "Google-Budget nicht ok" }, { status: 429 });
      const res = await osmCheck(db, Math.min(body.osmcheck.limit ?? 100, 200), !!body.osmcheck.dry);
      await flush();
      return Response.json(res);
    }
    if (Array.isArray(body.probe)) {
      const out = [];
      for (const q of body.probe) {
        const g = await lookup(q, !!body.region);
        out.push({ q, google: g?.displayName?.text, address: g?.formattedAddress, type: g?.primaryType, rating: g?.rating, count: g?.userRatingCount, status: g?.businessStatus });
      }
      return Response.json({ probe: out });
    }
    const what = body.what ?? "all";
    const doLists = what === "all" || what === "lists";
    const doGroups = what === "all" || what === "groups";
    const lists = doLists ? await checkLists(LISTS) : [];
    const covers = doGroups ? await Promise.all(GROUPS.map((g) => cover(g.cover))) : [];

    await flush();
    if (body.action !== "write") {
      return Response.json({
        dryRun: true,
        lists: lists.map(({ list, rows }) => ({
          title: list.title, ok: rows.filter((r) => r.ok).length,
          places: rows.map((r) => ({ name: r.p.name, google: r.g?.displayName?.text, address: r.g?.formattedAddress,
            type: r.g?.primaryType, rating: r.g?.rating, count: r.g?.userRatingCount, ok: r.ok, why: r.why })),
        })),
        groups: GROUPS.map((g, i) => ({ name: g.name, cover: covers[i] })),
      });
    }

    const { data: prof } = await db.from("profiles").select("id").eq("username", "dale").single();
    if (!prof) return Response.json({ error: "Konto dale fehlt" }, { status: 500 });
    const result: any = { lists: [], groups: [] };

    for (const { list, rows } of lists) {
      const { data: ex } = await db.from("lists").select("id").eq("owner_id", prof.id)
        .in("title", [list.title, ...(list.renamedFrom ? [list.renamedFrom] : [])]).limit(1).maybeSingle();
      let id = ex?.id;
      if (id) await db.from("lists").update({ title: list.title, description: list.description, emoji: list.emoji }).eq("id", id);
      if (!id) {
        const { data: created, error } = await db.from("lists").insert({
          owner_id: prof.id, title: list.title, description: list.description, emoji: list.emoji, is_public: true,
          ...(list.expires ? { expires_at: list.expires } : {}),
        }).select("id").single();
        if (error || !created) { result.lists.push({ title: list.title, error: error?.message }); continue; }
        id = created.id;
        await new Promise((r) => setTimeout(r, 20));
      }
      const entries = [];
      let pos = 0;
      for (const r of rows.filter((x) => x.ok)) {
        const g = r.g;
        const { data: spot } = await db.from("spots").upsert({
          google_place_id: g.id, category: category(g.primaryType, g.types ?? []), city: "München",
          lat: g.location?.latitude, lng: g.location?.longitude, location_cached_at: new Date().toISOString(),
        }, { onConflict: "google_place_id" }).select("id, osm_id, name").single();
        // OSM-Abgleich nur über Nähe kann den Nachbarladen erwischen (15.12.: Döner
        // hieß "Khana Khazana"). Passt der OSM-Name nicht zum Google-Namen: lösen.
        if (spot?.osm_id && !sameName(spot.name, g.displayName?.text)) {
          await db.from("spots").update({ osm_id: null, name: null, kind: null, kind_label: null, address: null, district: null,
            opening_hours: null, website: null, fame: 0, chain: false, osm_synced_at: null }).eq("id", spot.id);
          result.unlinked = [...(result.unlinked ?? []), { osm: spot.name, google: g.displayName?.text }];
        }
        if (spot) entries.push({ list_id: id, spot_id: spot.id, position: pos++, note: r.p.note });
      }
      await db.from("list_spots").delete().eq("list_id", id);
      if (entries.length) await db.from("list_spots").insert(entries);
      result.lists.push({ title: list.title, spots: entries.length });
    }

    for (const [i, g] of GROUPS.entries()) {
      const { data: ex } = await db.from("groups").select("id").eq("owner_id", prof.id).eq("name", g.name).maybeSingle();
      const row = { name: g.name, about: g.about, category: g.category, women_only: !!g.women_only, is_public: true,
        city: "München", cover_url: covers[i]?.url ?? null };
      const { error } = ex
        ? await db.from("groups").update(row).eq("id", ex.id)
        : await db.from("groups").insert({ ...row, owner_id: prof.id });
      result.groups.push({ name: g.name, error: error?.message });
    }
    return Response.json(result);
  } catch (e) {
    console.error(e);
    return Response.json({ error: String(e) }, { status: 500 });
  }
});
