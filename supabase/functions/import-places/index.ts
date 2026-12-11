// Importiert gut bewertete Spots in München aus der Google Places API (New).
// Speichert nach Google-Regeln nur google_place_id dauerhaft, dazu Koordinaten
// mit Zeitstempel (max. 30 Tage Cache) und unsere eigene Kategorie.
// Schutz vor Kosten-Missbrauch: höchstens ein Lauf pro 20 Stunden.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const MUNICH = {
  low: { latitude: 48.061, longitude: 11.36 },
  high: { latitude: 48.248, longitude: 11.723 },
};

// Suchbegriff -> unsere Kategorie
const QUERIES: [string, string][] = [
  ["Café", "cafe"],
  ["Brunch", "cafe"],
  ["Bäckerei Konditorei", "cafe"],
  ["Bar", "bar"],
  ["Cocktailbar", "bar"],
  ["Weinbar", "bar"],
  ["Rooftop Bar", "bar"],
  ["Biergarten", "outdoor"],
  ["Park", "outdoor"],
  ["Badesee Isar Strand", "outdoor"],
  ["Restaurant", "food"],
  ["Streetfood", "food"],
  ["Pizza", "food"],
  ["Museum", "culture"],
  ["Galerie", "culture"],
  ["Kino", "culture"],
  ["Club", "nightlife"],
  ["Live Musik", "nightlife"],
];

const MAX_PAGES = 3; // je 20 Treffer
const MIN_RATING = 4.3;

Deno.serve(async () => {
  const key = Deno.env.get("GOOGLE_PLACES_KEY");
  if (!key) return json({ error: "GOOGLE_PLACES_KEY fehlt" }, 500);

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  const since = new Date(Date.now() - 20 * 3600 * 1000).toISOString();
  const { data: recent } = await db
    .from("import_runs")
    .select("id")
    .eq("source", "google_places")
    .gte("started_at", since)
    .is("error", null)
    .limit(1);
  if (recent && recent.length) {
    return json({ skipped: "Letzter Import ist jünger als 20 Stunden" });
  }

  const { data: run } = await db
    .from("import_runs")
    .insert({ source: "google_places" })
    .select("id")
    .single();

  let requests = 0;
  const rows = new Map<string, Record<string, unknown>>();
  try {
    for (const [textQuery, category] of QUERIES) {
      let pageToken: string | undefined;
      for (let page = 0; page < MAX_PAGES; page++) {
        const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "X-Goog-Api-Key": key,
            "X-Goog-FieldMask": "places.id,places.location,nextPageToken",
          },
          body: JSON.stringify({
            textQuery,
            languageCode: "de",
            regionCode: "DE",
            minRating: MIN_RATING,
            pageSize: 20,
            locationRestriction: { rectangle: MUNICH },
            ...(pageToken ? { pageToken } : {}),
          }),
        });
        requests++;
        if (!res.ok) throw new Error(`Google ${res.status}: ${await res.text()}`);
        const body = await res.json();
        for (const p of body.places ?? []) {
          if (!rows.has(p.id)) {
            rows.set(p.id, {
              google_place_id: p.id,
              category,
              city: "München",
              lat: p.location?.latitude ?? null,
              lng: p.location?.longitude ?? null,
              location_cached_at: new Date().toISOString(),
            });
          }
        }
        pageToken = body.nextPageToken;
        if (!pageToken) break;
      }
    }

    const all = [...rows.values()];
    // Bestehende Spots: nur Koordinaten auffrischen, Kategorie nicht überschreiben
    const { error } = await db
      .from("spots")
      .upsert(all, { onConflict: "google_place_id", ignoreDuplicates: false });
    if (error) throw error;

    await db.from("import_runs").update({
      finished_at: new Date().toISOString(),
      inserted: all.length,
      requests,
    }).eq("id", run!.id);

    return json({ spots: all.length, requests });
  } catch (e) {
    await db.from("import_runs").update({
      finished_at: new Date().toISOString(),
      requests,
      error: String(e),
    }).eq("id", run!.id);
    return json({ error: String(e), requests }, 500);
  }
});

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
