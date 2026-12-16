// local-top: Bestenliste je Münchner Viertel (Belal 15.12. abends).
//
// Einmal im Monat (Cron local_top_cron, täglich 03:15 UTC, macht aber nur etwas,
// wenn der letzte Durchlauf über 28 Tage her ist) fragt die Funktion für jedes
// zentrale Viertel bei Google Text Search die Bars, Restaurants, Cafés und
// Erlebnisse ab, wählt nach Beliebtheit (viele Bewertungen zählen stark, Belal
// 16.12.: "angesagt" statt "Geheimtipp") die besten gut 25 und
// speichert NUR die Auswahl in local_top (Ort + Rang). Bewertungen und Namen
// werden nicht gespeichert (Google-Bedingungen), nur die place_id in spots.
//
// Aufruf: Cron über x-push-secret (push_hook_ok), von Hand über x-demo-secret.
// Body: {"force":true} ignoriert die 28 Tage, {"dry":true} schreibt nichts,
// {"areas":["lehel"]} nur diese Viertel.
// Kosten: 18 Viertel x 6 Suchen (Bar und Restaurant je 2 Seiten) x 3,5 ct ≈ 3,80 €.
import { createClient } from "npm:@supabase/supabase-js@2";
import { category } from "./cats.ts";
import { budget, flush, meter } from "../_shared/budget.ts";

const DEMO_SHA256 = "1853170d0c4ff26e7587b9365754339779eab57366234be95fd6238127bcc5fa";

// Mittelpunkt je Viertel; gesucht wird im Rechteck ±0,008° Breite (~900 m).
const AREAS: { key: string; lat: number; lng: number }[] = [
  { key: "altstadt", lat: 48.1374, lng: 11.5755 },
  { key: "lehel", lat: 48.1395, lng: 11.5880 },
  { key: "maxvorstadt-uni", lat: 48.1500, lng: 11.5780 },
  { key: "maxvorstadt-west", lat: 48.1470, lng: 11.5630 },
  { key: "schwabing", lat: 48.1620, lng: 11.5860 },
  { key: "schwabing-west", lat: 48.1600, lng: 11.5700 },
  { key: "glockenbach", lat: 48.1310, lng: 11.5700 },
  { key: "gaertnerplatz", lat: 48.1320, lng: 11.5780 },
  { key: "schlachthof", lat: 48.1250, lng: 11.5600 },
  { key: "haidhausen", lat: 48.1310, lng: 11.5950 },
  { key: "au", lat: 48.1240, lng: 11.5860 },
  { key: "westend", lat: 48.1360, lng: 11.5420 },
  { key: "ludwigsvorstadt", lat: 48.1380, lng: 11.5600 },
  { key: "neuhausen", lat: 48.1550, lng: 11.5350 },
  { key: "sendling", lat: 48.1180, lng: 11.5450 },
  { key: "giesing", lat: 48.1130, lng: 11.5800 },
  { key: "bogenhausen", lat: 48.1450, lng: 11.6050 },
  { key: "nymphenburg", lat: 48.1580, lng: 11.5150 },
];

// Was wir je Viertel suchen und wie viele davon in die Bestenliste kommen.
// Erlebnis: Dinge, die man abends/zusammen machen kann (Belal: Essen, Drinks,
// Aktivitäten vor Sehenswürdigkeiten).
// min: so viele Bewertungen braucht ein Ort mindestens. pages: Trefferseiten
// (je 20) bei Google.
const SLOTS: { slot: string; q: string; take: number; cats: string[]; min: number; pages: number }[] = [
  { slot: "bar", q: "Bar", take: 8, cats: ["bar", "nightlife"], min: 300, pages: 2 },
  { slot: "food", q: "Restaurant", take: 10, cats: ["food"], min: 300, pages: 2 },
  { slot: "cafe", q: "Café", take: 6, cats: ["cafe"], min: 300, pages: 1 },
  { slot: "do", q: "Kino Theater Livemusik Bouldern Bowling Club", take: 4, cats: ["culture", "nightlife", "sport"], min: 150, pages: 1 },
];

const MASK = "nextPageToken,places.id,places.location,places.primaryType,places.types,places.rating,places.userRatingCount,places.businessStatus,places.displayName";
const CHAIN = /\b(mc ?donald'?s|burger king|kfc|subway|starbucks|vapiano|l'?osteria|hans im gl(ü|ue)ck|dean ?(&|and|und) ?david|backwerk|coffee fellows|espresso house|balzac|five guys|peter pane|block house|nordsee|sausalitos|cinemaxx|cineplex|mathäser|bowling world)\b/i;

type Hit = { id: string; lat: number; lng: number; type?: string; types: string[]; rating: number; count: number; name: string };

async function search(q: string, a: { lat: number; lng: number }, pages = 1): Promise<Hit[]> {
  const d = 0.008, e = 0.012;
  const out: Hit[] = [];
  let token: string | undefined;
  for (let page = 0; page < pages; page++) {
    const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!, "X-Goog-FieldMask": MASK },
      body: JSON.stringify({ textQuery: q, languageCode: "de", pageSize: 20, ...(token ? { pageToken: token } : {}),
        locationRestriction: { rectangle: { low: { latitude: a.lat - d, longitude: a.lng - e }, high: { latitude: a.lat + d, longitude: a.lng + e } } } }),
    });
    const j = await res.json();
    if (!res.ok || j.error) throw new Error(j.error?.message ?? `HTTP ${res.status}`);
    out.push(...(j.places ?? [])
      .filter((p: any) => p.businessStatus === "OPERATIONAL" && p.location && p.rating && p.userRatingCount)
      .map((p: any) => ({ id: p.id, lat: p.location.latitude, lng: p.location.longitude, type: p.primaryType, types: p.types ?? [],
        rating: p.rating, count: p.userRatingCount, name: p.displayName?.text ?? "" })));
    token = j.nextPageToken;
    if (!token) break;
  }
  return out;
}

/** Beliebtheit (Belal 16.12.): Früher zählte fast nur die Sternezahl, dadurch
 *  stand der kleine Laden mit 4,9 bei 120 Stimmen vor dem Lokal mit 4,6 bei
 *  3.000. Jetzt zählt die Zahl der Bewertungen stark: jede Verzehnfachung
 *  wiegt so viel wie ein ganzer Stern. Die Sterne werden vorher zur Mitte
 *  gezogen (Bayes), damit wenige Stimmen nicht blenden. */
function score(h: Hit, m: number, c: number) {
  const stars = (h.count * h.rating + m * c) / (h.count + m);
  return stars + Math.log10(h.count);
}

/** Gleicher Ort dem Namen nach: ohne Art-Wörter, Akzente und Satzzeichen. */
function norm(s: string): string[] {
  return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/ß/g, "ss")
    .replace(/[^a-z0-9 ]+/g, " ").split(/\s+/)
    .filter((w) => w.length > 1 && !/^(cafe|caffe|coffee|restaurant|ristorante|trattoria|bar|pub|wirtshaus|gasthaus|muenchen|munchen|munich|gmbh|the|der|die|das|und|and|im|am|in)$/.test(w));
}
function sameName(a: string, b: string): boolean {
  const x = norm(a), y = norm(b);
  if (!x.length || !y.length) return false;
  const xs = x.join(""), ys = y.join("");
  if (xs.length >= 4 && ys.length >= 4 && (xs.includes(ys) || ys.includes(xs))) return true;
  const both = x.filter((w) => y.includes(w)).length;
  return both / Math.min(x.length, y.length) >= 0.67 && both >= 1 && x.filter((w) => y.includes(w)).join("").length >= 4;
}

Deno.serve(async (req) => {
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const demo = req.headers.get("x-demo-secret") ?? "";
  const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(demo))))
    .map((b) => b.toString(16).padStart(2, "0")).join("");
  let allowed = !!demo && hash === DEMO_SHA256;
  const hook = req.headers.get("x-push-secret") ?? "";
  if (!allowed && hook) allowed = (await db.rpc("push_hook_ok", { s: hook })).data === true;
  if (!allowed) return Response.json({ error: "nicht erlaubt" }, { status: 401 });
  const body = await req.json().catch(() => ({}));
  meter(db);

  if (!body.force) {
    const { data } = await db.from("local_top").select("refreshed_at").order("refreshed_at", { ascending: false }).limit(1);
    const last = data?.[0]?.refreshed_at ? new Date(data[0].refreshed_at).getTime() : 0;
    if (Date.now() - last < 28 * 86400_000) return Response.json({ skipped: "letzter Durchlauf unter 28 Tagen" });
  }
  if ((await budget(db)).google !== "ok") return Response.json({ skipped: "Google-Budget nicht ok, morgen erneut" }, { status: 429 });

  const areas = Array.isArray(body.areas) ? AREAS.filter((a) => body.areas.includes(a.key)) : AREAS;
  const picks: { area: string; hit: Hit; cat: string; rank: number }[] = [];
  const report: Record<string, string[]> = {};
  try {
    for (const a of areas) {
      const used = new Set<string>();
      report[a.key] = [];
      for (const s of SLOTS) {
        const hits = (await search(s.q, a, s.pages))
          .map((h) => ({ h, cat: category(h.type, h.types) }))
          .filter(({ h, cat }) => s.cats.includes(cat) && h.count >= s.min && h.rating >= 4.2 && !CHAIN.test(h.name) && !used.has(h.id));
        if (!hits.length) continue;
        const counts = hits.map(({ h }) => h.count).sort((x, y) => x - y);
        const m = Math.max(300, counts[Math.floor(counts.length / 2)]);
        const c = hits.reduce((sum, { h }) => sum + h.rating, 0) / hits.length;
        hits.sort((x, y) => score(y.h, m, c) - score(x.h, m, c));
        hits.slice(0, s.take).forEach(({ h, cat }, i) => {
          used.add(h.id);
          picks.push({ area: a.key, hit: h, cat, rank: i + 1 });
          report[a.key].push(`${s.slot}: ${h.name}`);
        });
      }
    }
  } catch (e) {
    await flush();
    return Response.json({ error: String(e), report }, { status: 500 });
  }

  if (body.dry) {
    await flush();
    return Response.json({ dry: true, picks: picks.length, report });
  }

  // Orte anlegen, die wir noch nicht kennen (nur place_id, Kategorie, Lage).
  const ids = [...new Set(picks.map((p) => p.hit.id))];
  const known = new Map<string, string>();
  for (let i = 0; i < ids.length; i += 100) {
    const { data } = await db.from("spots").select("id,google_place_id").in("google_place_id", ids.slice(i, i + 100));
    for (const r of data ?? []) known.set(r.google_place_id, r.id);
  }
  const fresh = picks.filter((p) => !known.has(p.hit.id));
  const now = new Date().toISOString();
  if (fresh.length) {
    const rows = [...new Map(fresh.map((p) => [p.hit.id, { google_place_id: p.hit.id, category: p.cat, city: "München",
      lat: p.hit.lat, lng: p.hit.lng, location_cached_at: now }])).values()];
    const { data, error } = await db.from("spots").insert(rows).select("id,google_place_id");
    if (error) return Response.json({ error: error.message }, { status: 500 });
    for (const r of data ?? []) known.set(r.google_place_id, r.id);
  }
  // Eigene Namen (Belal 16.12.): ohne Google darf kein guter Ort namenlos
  // sein. Google-Namen speichern wir nicht. Der Name aus der Suche dient nur
  // zum Abgleich: liegt ein eigener Ort (OSM/Overture) mit gleichem Namen
  // direkt daneben, zeigt die Bestenliste auf ihn bzw. bekommt unser Ort
  // dessen Namen.
  let named = 0;
  {
    const freshIds = new Set(fresh.map((p) => known.get(p.hit.id)));
    const sids = [...new Set(picks.map((p) => known.get(p.hit.id)).filter(Boolean))] as string[];
    const hasName = new Set<string>();
    for (let i = 0; i < sids.length; i += 100) {
      const { data } = await db.from("spots").select("id").in("id", sids.slice(i, i + 100)).not("name", "is", null);
      for (const r of data ?? []) hasName.add(r.id);
    }
    const todo = [...new Map(picks.filter((p) => !hasName.has(known.get(p.hit.id)!)).map((p) => [p.hit.id, p])).values()];
    for (let i = 0; i < todo.length; i += 8) {
      await Promise.all(todo.slice(i, i + 8).map(async (p) => {
        const sid = known.get(p.hit.id);
        if (!sid) return;
        const box = (q: any) => q.gte("lat", p.hit.lat - 0.0007).lte("lat", p.hit.lat + 0.0007)
          .gte("lng", p.hit.lng - 0.001).lte("lng", p.hit.lng + 0.001);
        const { data: own } = await box(db.from("spots").select("id,name").eq("hidden", false).not("name", "is", null));
        const twin = (own ?? []).find((r: any) => r.id !== sid && sameName(r.name, p.hit.name));
        if (twin) {
          known.set(p.hit.id, twin.id);
          // Die eben angelegte namenlose Zeile wäre nur ein Doppel.
          if (freshIds.has(sid)) await db.from("spots").update({ hidden: true }).eq("id", sid);
          named++;
          return;
        }
        const { data: ov } = await box(db.from("overture_places").select("name"));
        const o = (ov ?? []).find((r: any) => sameName(r.name, p.hit.name));
        if (o) {
          await db.from("spots").update({ name: o.name }).eq("id", sid).is("name", null);
          named++;
        }
      }));
    }
  }

  // Ausgeblendete Orte (dauerhaft zu, von Hand versteckt) wieder ausschließen.
  const { data: hidden } = await db.from("spots").select("id").in("id", [...known.values()]).eq("hidden", true);
  const skip = new Set((hidden ?? []).map((r: any) => r.id));
  const rows = picks
    .map((p) => ({ area: p.area, spot_id: known.get(p.hit.id)!, category: p.cat, rank: p.rank, refreshed_at: now }))
    .filter((r) => r.spot_id && !skip.has(r.spot_id));
  const uniq = [...new Map(rows.map((r) => [`${r.area}|${r.spot_id}`, r])).values()];

  // Nur die neu gesuchten Viertel ersetzen.
  await db.from("local_top").delete().in("area", areas.map((a) => a.key));
  const { error } = await db.from("local_top").insert(uniq);
  await flush();
  if (error) return Response.json({ error: error.message }, { status: 500 });
  return Response.json({ ok: true, areas: areas.length, picks: uniq.length, newSpots: fresh.length, named, report });
});
