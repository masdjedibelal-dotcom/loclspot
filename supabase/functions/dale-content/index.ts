// dale-content: Start-Listen und -Gruppen vom Konto "dale" prüfen und (nur auf Belals Wort) einspielen.
// Nur mit Header x-demo-secret (gleiches Geheimnis wie demo, geprüft über SHA-256).
// Inhalte im Body: {"lists":[...],"groups":[...]} (aus content.ts). {"probe":["Suchtext", …]} prüft nur Suchtexte.
// {"action":"check"}  Probelauf: jeder Ort über Google prüfen, Titelbilder für Gruppen suchen. Schreibt nichts.
// {"action":"write","what":"lists"|"groups"|"all"}  einspielen (nur auf Belals Wort).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { category } from "./cats.ts";
// Typen wie in content.ts (dort stehen die Inhalte als Quelle).
type Place = { q: string; note: string; name: string };
type CList = { title: string; emoji: string; description: string; fresh?: boolean; region?: boolean; expires?: string; places: Place[] };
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

async function checkLists(LISTS: CList[]) {
  const cache = new Map<string, any>();
  const out: { list: CList; rows: { p: Place; g: any; ok: boolean; why: string }[] }[] = [];
  for (const l of LISTS) {
    const rows = [];
    for (const p of l.places) {
      const g = cache.has(p.q) ? cache.get(p.q) : await lookup(p.q, !!l.region);
      cache.set(p.q, g);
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
  try {
    // Inhalte kommen im Aufruf mit (Quelle: content.ts, per tool/dale_content_body.mjs erzeugt).
    const LISTS: CList[] = body.lists ?? [];
    const GROUPS: Group[] = body.groups ?? [];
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
      const { data: ex } = await db.from("lists").select("id").eq("owner_id", prof.id).eq("title", list.title).maybeSingle();
      let id = ex?.id;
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
        }, { onConflict: "google_place_id" }).select("id").single();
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
