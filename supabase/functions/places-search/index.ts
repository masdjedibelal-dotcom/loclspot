// Suche nach Orten per Text ("Brunch", "Café Frischhut") rund um den Standort.
// 1) Ein Text-Search-Aufruf liefert gleich Name, Art, Adresse und Ort (Pro-Stufe, 1 Aufruf
//    statt früher 1 + bis zu 20 Details-Abfragen, Belal 14.12.: ca. 10x billiger),
// 2) Treffer als Spots speichern (nur place_id + Koordinaten), damit man Momente/Events/Listen anhängen kann.
// Body: {"q": "Brunch", "lat": 48.15, "lng": 11.58}
// Top-Listen (13.12.): optional "radiusKm" = nur Treffer in diesem Umkreis (bis 20 statt 10).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { guard } from "../_shared/guard.ts";
import { budget, flush, meter } from "../_shared/budget.ts";
import { inRegion, regionCenter } from "../_shared/region.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function category(t: string | null | undefined): string {
  const x = String(t ?? "");
  if (/cafe|coffee|bakery|breakfast|brunch|tea_house|dessert/.test(x)) return "cafe";
  if (/night_club|live_music|concert/.test(x)) return "nightlife";
  if (/bar|pub|beer_garden/.test(x)) return x === "beer_garden" ? "outdoor" : "bar";
  if (/park|beach|garden|hiking|lake|playground/.test(x)) return "outdoor";
  if (/museum|gallery|theater|cinema|movie|library|tourist_attraction/.test(x)) return "culture";
  if (/restaurant|food|meal|pizza|ramen|sushi|burger|kebab|bistro/.test(x)) return "food";
  return "other";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const key = Deno.env.get("GOOGLE_PLACES_KEY");
  if (!key) return Response.json({ error: "GOOGLE_PLACES_KEY fehlt" }, { status: 500, headers: cors });
  let q = "", lat = 48.137, lng = 11.575, radiusKm = 0;
  try {
    const b = await req.json();
    q = String(b.q ?? "").trim().slice(0, 80);
    if (Number.isFinite(Number(b.lat)) && Number.isFinite(Number(b.lng))) {
      lat = Number(b.lat);
      lng = Number(b.lng);
    }
    if (Number.isFinite(Number(b.radiusKm))) radiusKm = Math.min(30, Math.max(0, Number(b.radiusKm)));
  } catch { /* leer */ }
  if (q.length < 2) return Response.json({ results: [] }, { headers: cors });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const blocked = await guard(req, db, cors, { fn: "places-search", userMax: 80, requireUser: true });
  if (blocked) return blocked;

  // Belal 15.12.: Suche nur im dale-Gebiet. Liegt der Standort außerhalb,
  // sucht sie um die Mitte von München.
  if (!(await inRegion(db, lat, lng))) ({ lat, lng } = await regionCenter(db));

  // Globales Kostenbudget erreicht: leere Trefferliste statt Fehler.
  meter(db);
  if ((await budget(db)).google === "hard") return Response.json({ results: [], limited: true }, { headers: cors });

  const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: {
      "Content-Type": "application/json", "X-Goog-Api-Key": key,
      "X-Goog-FieldMask": "places.id,places.displayName,places.primaryType,places.primaryTypeDisplayName," +
        "places.shortFormattedAddress,places.location,places.businessStatus",
    },
    body: JSON.stringify({
      textQuery: q,
      languageCode: "de",
      regionCode: "DE",
      pageSize: radiusKm > 0 ? 20 : 10,
      ...(radiusKm > 0
        ? {
          locationRestriction: {
            rectangle: {
              low: { latitude: lat - radiusKm / 111, longitude: lng - radiusKm / (111 * Math.cos(lat * Math.PI / 180)) },
              high: { latitude: lat + radiusKm / 111, longitude: lng + radiusKm / (111 * Math.cos(lat * Math.PI / 180)) },
            },
          },
        }
        : { locationBias: { circle: { center: { latitude: lat, longitude: lng }, radius: 20000 } } }),
    }),
  });
  await flush();
  if (!res.ok) return Response.json({ error: `Google ${res.status}` }, { status: 502, headers: cors });
  // deno-lint-ignore no-explicit-any
  const places: any[] = (await res.json()).places ?? [];

  // Dauerhaft geschlossene Orte nie anlegen oder zeigen (Belal 13.12.).
  const closed = places.filter((p) => p.businessStatus === "CLOSED_PERMANENTLY").map((p) => p.id as string);
  const details = places.filter((p) => p.businessStatus !== "CLOSED_PERMANENTLY").map((p) => ({
    placeId: p.id as string,
    name: p.displayName?.text ?? null,
    type: p.primaryType ?? null,
    typeLabel: p.primaryTypeDisplayName?.text ?? null,
    shortAddress: p.shortFormattedAddress ?? null,
    lat: p.location?.latitude ?? null,
    lng: p.location?.longitude ?? null,
  }));
  if (closed.length) await db.from("spots").update({ hidden: true }).in("google_place_id", closed);
  const found = details;
  if (!found.length) return Response.json({ results: [] }, { headers: cors });

  const now = new Date().toISOString();
  await db.from("spots").upsert(found.map((d) => ({
    google_place_id: d.placeId, category: category(d.type), city: "",
    lat: d.lat, lng: d.lng, location_cached_at: now,
  })), { onConflict: "google_place_id", ignoreDuplicates: true });
  const { data: rows } = await db.from("spots").select("id, google_place_id, category, lat, lng")
    .in("google_place_id", found.map((d) => d.placeId));
  const byPlace = new Map((rows ?? []).map((r) => [r.google_place_id, r]));
  const results = found.map((d) => {
    const r = byPlace.get(d.placeId);
    return r ? { ...d, spotId: r.id, category: r.category, lat: r.lat ?? d.lat, lng: r.lng ?? d.lng } : null;
  }).filter(Boolean);
  return Response.json({ results }, { headers: cors });
});
