// Live-Suche: liefert Spots rund um einen Standort, überall in Deutschland.
// Body: {"lat": 48.13, "lng": 11.57, "radius": 1500}
// Ablauf: Zuerst schauen wir in unserer Datenbank. Nur wenn diese Gegend
// (Raster ca. 1 km) in den letzten 30 Tagen noch nie bei Google abgefragt wurde,
// fragen wir Google (Nearby Search) und speichern die Treffer (nur place_id +
// Koordinaten). So zahlt jede Gegend höchstens einmal im Monat.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { guard } from "../_shared/guard.ts";
import { budget, flush, meter } from "../_shared/budget.ts";
import { inRegion } from "../_shared/region.ts";

const TYPE_TO_CATEGORY: Record<string, string> = {
  cafe: "cafe", coffee_shop: "cafe", bakery: "cafe", brunch_restaurant: "cafe",
  breakfast_restaurant: "cafe", tea_house: "cafe",
  bar: "bar", wine_bar: "bar", pub: "bar", cocktail_bar: "bar", beer_garden: "outdoor",
  park: "outdoor", beach: "outdoor", hiking_area: "outdoor", garden: "outdoor",
  museum: "culture", art_gallery: "culture", movie_theater: "culture", performing_arts_theater: "culture",
  night_club: "nightlife", live_music_venue: "nightlife", concert_hall: "nightlife",
};
const INCLUDED_TYPES = [
  "cafe", "coffee_shop", "bakery", "bar", "wine_bar", "pub", "restaurant",
  "park", "museum", "art_gallery", "night_club", "movie_theater",
];

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  let lat: number, lng: number, radius: number;
  try {
    const b = await req.json();
    lat = Number(b.lat);
    lng = Number(b.lng);
    radius = Math.min(Math.max(Number(b.radius ?? 1500), 300), 5000);
  } catch (_) {
    return json({ error: "lat/lng fehlen" }, 400);
  }
  // nur Deutschland
  if (!(lat > 47.2 && lat < 55.1 && lng > 5.8 && lng < 15.1)) {
    return json({ error: "Nur innerhalb Deutschlands" }, 400);
  }

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  // Nur angemeldet (auch die reine Datenbank-Abfrage).
  const denied = await guard(req, db, cors, { fn: "spots-nearby", userMax: 1000, requireUser: true });
  if (denied) return denied;

  // Belal 15.12.: dale läuft nur in freigeschalteten Gebieten (München).
  // Außerhalb nichts liefern und vor allem nichts bei Google abfragen, auch
  // für ältere App-Versionen ohne Warteliste.
  if (!(await inRegion(db, lat, lng))) return json({ spots: [], fromGoogle: 0, outside: true });

  const cell = `${lat.toFixed(2)},${lng.toFixed(2)}`; // ca. 1 x 0,7 km
  const monthAgo = new Date(Date.now() - 30 * 24 * 3600 * 1000).toISOString();
  const { data: known } = await db
    .from("searched_cells")
    .select("cell")
    .eq("cell", cell)
    .gte("searched_at", monthAgo)
    .maybeSingle();

  let fromGoogle = 0;
  // Globales Kostenbudget: ab "soft" keine neuen Gegenden bei Google, nur Datenbank.
  meter(db);
  // München kommt komplett aus OpenStreetMap (Belal 15.12.): dort nie Google.
  const inOsm = lat > 48.061 && lat < 48.248 && lng > 11.36 && lng < 11.723;
  const googleOk = !inOsm && !known && (await budget(db)).google === "ok";
  if (googleOk) {
    // Nur neue Gegenden kosten Geld bei Google: dafür gilt ein Tageslimit.
    const blocked = await guard(req, db, cors, { fn: "spots-nearby-google", userMax: 60, requireUser: true });
    if (blocked) return blocked;
    const key = Deno.env.get("GOOGLE_PLACES_KEY");
    if (!key) return json({ error: "GOOGLE_PLACES_KEY fehlt" }, 500);
    const res = await fetch("https://places.googleapis.com/v1/places:searchNearby", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Goog-Api-Key": key,
        "X-Goog-FieldMask": "places.id,places.location,places.primaryType,places.businessStatus",
      },
      body: JSON.stringify({
        includedTypes: INCLUDED_TYPES,
        maxResultCount: 20,
        rankPreference: "POPULARITY",
        languageCode: "de",
        locationRestriction: { circle: { center: { latitude: lat, longitude: lng }, radius } },
      }),
    });
    if (!res.ok) return json({ error: `Google ${res.status}` }, 502);
    const body = await res.json();
    const now = new Date().toISOString();
    // Dauerhaft geschlossene Orte nie anlegen, vorhandene ausblenden (Belal 13.12.).
    const gone = (body.places ?? []).filter((p: any) => p.businessStatus === "CLOSED_PERMANENTLY").map((p: any) => p.id);
    if (gone.length) await db.from("spots").update({ hidden: true }).in("google_place_id", gone);
    const rows = (body.places ?? []).filter((p: any) => p.businessStatus !== "CLOSED_PERMANENTLY").map((p: any) => ({
      google_place_id: p.id,
      category: TYPE_TO_CATEGORY[p.primaryType] ?? (String(p.primaryType ?? "").includes("restaurant") ? "food" : "other"),
      city: "",
      lat: p.location?.latitude ?? null,
      lng: p.location?.longitude ?? null,
      location_cached_at: now,
    }));
    if (rows.length) {
      // vorhandene Spots behalten ihre Kategorie und Stadt
      await db.from("spots").upsert(rows, { onConflict: "google_place_id", ignoreDuplicates: true });
    }
    await db.from("searched_cells").upsert({ cell, searched_at: now });
    fromGoogle = rows.length;
    await flush();
  }

  // Ausschnitt aus unserer Datenbank (grobes Rechteck um den Radius)
  const dLat = radius / 111000;
  const dLng = radius / (111000 * Math.cos((lat * Math.PI) / 180));
  const { data: spots, error } = await db
    .from("spots")
    .select("id, google_place_id, category, mood, blurb, city, lat, lng, hidden, name, kind, kind_label, address, district, opening_hours, website, fame, chain, photo_url, photo_credit, photo_license, photo_page")
    .gte("lat", lat - dLat).lte("lat", lat + dLat)
    .gte("lng", lng - dLng).lte("lng", lng + dLng)
    .eq("hidden", false)
    // Viele Orte im Ausschnitt: bekanntere zuerst (OSM-"fame").
    .order("fame", { ascending: false })
    .limit(200);
  if (error) return json({ error: error.message }, 500);

  return json({ spots, fromGoogle });
});

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}
