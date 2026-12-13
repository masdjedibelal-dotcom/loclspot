// Importiert gut bewertete Spots einer Stadt (Body: {"city": "Berlin"}) aus der Google Places API (New).
// Speichert nach Google-Regeln nur google_place_id dauerhaft, dazu Koordinaten
// mit Zeitstempel (max. 30 Tage Cache) und unsere eigene Kategorie.
// Schutz vor Kosten-Missbrauch: nur mit Geheimschlüssel, höchstens ein Lauf pro Stadt und 20 Stunden.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

// Die 20 größten Städte: Mittelpunkt und halbe Ausdehnung in Grad
const CITIES: Record<string, [number, number, number, number]> = {
  "München": [48.1545, 11.5415, 0.0935, 0.1815],
  "Berlin": [52.52, 13.405, 0.17, 0.3],
  "Hamburg": [53.55, 9.99, 0.13, 0.25],
  "Köln": [50.94, 6.96, 0.1, 0.15],
  "Frankfurt am Main": [50.11, 8.68, 0.07, 0.12],
  "Stuttgart": [48.78, 9.18, 0.07, 0.1],
  "Düsseldorf": [51.23, 6.78, 0.08, 0.1],
  "Leipzig": [51.34, 12.37, 0.08, 0.12],
  "Dortmund": [51.51, 7.47, 0.08, 0.13],
  "Essen": [51.46, 7.01, 0.07, 0.1],
  "Bremen": [53.08, 8.8, 0.08, 0.15],
  "Dresden": [51.05, 13.74, 0.08, 0.13],
  "Hannover": [52.375, 9.73, 0.07, 0.1],
  "Nürnberg": [49.45, 11.08, 0.07, 0.1],
  "Duisburg": [51.43, 6.76, 0.08, 0.08],
  "Bochum": [51.48, 7.22, 0.05, 0.08],
  "Wuppertal": [51.26, 7.15, 0.05, 0.1],
  "Bielefeld": [52.02, 8.53, 0.07, 0.1],
  "Bonn": [50.73, 7.1, 0.06, 0.08],
  "Münster": [51.96, 7.63, 0.07, 0.1],
};

function box(city: string) {
  const [lat, lng, dlat, dlng] = CITIES[city];
  return {
    low: { latitude: lat - dlat, longitude: lng - dlng },
    high: { latitude: lat + dlat, longitude: lng + dlng },
  };
}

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
  ["Badesee Flussufer Strand", "outdoor"],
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

// Nur für Belal: gleicher Geheimschlüssel wie bei "demo" (Header x-demo-secret, nur Prüfsumme im Code).
const SECRET_SHA256 = "1853170d0c4ff26e7587b9365754339779eab57366234be95fd6238127bcc5fa";

Deno.serve(async (req) => {
  const given = new TextEncoder().encode(req.headers.get("x-demo-secret") ?? "");
  const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", given)))
    .map((b) => b.toString(16).padStart(2, "0")).join("");
  if (hash !== SECRET_SHA256) return json({ error: "nicht erlaubt" }, 401);
  let city = "München";
  try {
    const body = await req.json();
    if (body?.city) city = String(body.city);
  } catch (_) { /* kein Body: München */ }
  if (!CITIES[city]) return json({ error: `Unbekannte Stadt: ${city}`, cities: Object.keys(CITIES) }, 400);
  const source = `google_places:${city}`;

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
    .eq("source", source)
    .gte("started_at", since)
    .limit(1); // auch fehlgeschlagene Läufe zählen, sonst bei Google-Fehlern endlos
  if (recent && recent.length) {
    return json({ skipped: "Letzter Import ist jünger als 20 Stunden" });
  }

  const { data: run } = await db
    .from("import_runs")
    .insert({ source })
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
            locationRestriction: { rectangle: box(city) },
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
              city,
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
