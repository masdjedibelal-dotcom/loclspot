// Lädt Spot-Details live aus der Google Places API (New). Nichts davon wird gespeichert.
// Body: {"ids": ["<google_place_id>" | "spot:<spot-uuid>", ...], "level": "card" | "cover" | "full"}
// Seit 15.12. kommen Namen/Art/Öffnungszeiten aus OpenStreetMap (spots.name usw.).
// Spots aus OSM haben anfangs keine google_place_id: die App schickt dann
// "spot:<uuid>", und wir suchen die Google-ID einmalig über die kostenlose
// Text Search (nur IDs) mit dem OSM-Namen und speichern sie (place_id darf
// gespeichert werden).
//  - card: Name, Art, Kurzadresse (Pro-SKU), bis zu 20 IDs pro Aufruf
//  - cover: nur das Titelbild, bis zu 12 IDs. Orte mit eigenem Foto
//    (spots.photo_url, Wikimedia Commons) kommen ohne Google zurück.
//  - full: zusätzlich Bewertung, Öffnungszeiten, Links (1 ID); mit "photos": true
//    auch bis zu 3 Fotos
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { guard } from "../_shared/guard.ts";
import { budget, flush, meter } from "../_shared/budget.ts";
import { inRegion } from "../_shared/region.ts";

// rating/userRatingCount nur intern fürs Ranking (nie angezeigt, nicht gespeichert).
// Öffnungszeiten (Belal 14.12.: bei wenig Leben nur zeigen, was noch 1 Std.
// offen hat): gleiche Enterprise-Stufe wie rating, kostet also nichts extra.
const CARD = "id,displayName,primaryType,primaryTypeDisplayName,shortFormattedAddress,location,rating,userRatingCount,businessStatus," +
  "currentOpeningHours.openNow,currentOpeningHours.nextCloseTime,currentOpeningHours.nextOpenTime";
const FULL = CARD +
  ",formattedAddress,regularOpeningHours.weekdayDescriptions," +
  "googleMapsUri,websiteUri,editorialSummary,photos,internationalPhoneNumber,nationalPhoneNumber,reservable";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

type Photo = { name: string; authorAttributions?: { displayName?: string; uri?: string }[] };

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const key = Deno.env.get("GOOGLE_PLACES_KEY");
  if (!key) return Response.json({ error: "GOOGLE_PLACES_KEY fehlt" }, { status: 500, headers: cors });

  let body: { ids?: unknown; level?: unknown; photos?: unknown };
  try {
    body = await req.json();
  } catch {
    return Response.json({ error: "Ungültiger Body" }, { status: 400, headers: cors });
  }
  const full = body.level === "full";
  const cover = body.level === "cover";
  // Nur angemeldet, mit Tageslimit (full = Details + Fotos, am teuersten).
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const blocked = await guard(req, db, cors, full
    ? { fn: "place-details-full", userMax: 150, requireUser: true }
    : cover
    ? { fn: "place-details-cover", userMax: 400, requireUser: true }
    : { fn: "place-details-card", userMax: 600, requireUser: true });
  if (blocked) return blocked;
  // Globales Kostenbudget: ab "soft" keine Titelbilder und Spot-Fotos mehr,
  // bei "hard" gar keine Google-Abfragen. Die App zeigt dann Kacheln ohne
  // Google-Infos, aber keinen Fehler.
  let ids = (Array.isArray(body.ids) ? body.ids : [])
    .filter((x): x is string => typeof x === "string" && /^([A-Za-z0-9_-]{10,300}|spot:[0-9a-f-]{36})$/.test(x))
    .slice(0, full ? 1 : cover ? 12 : 20);
  if (!ids.length) return Response.json({ places: [] }, { headers: cors });

  // Eigene Ortsfotos (Belal 15.12.: einmal laden, behalten): Orte mit
  // spots.photo_url bekommen ihr gespeichertes Foto von Wikimedia Commons,
  // ohne Google und auch im Sparmodus. Nur der Rest geht an Google.
  const own: Record<string, unknown>[] = [];
  if (cover) {
    const gids = ids.filter((x) => !x.startsWith("spot:"));
    const uids = ids.filter((x) => x.startsWith("spot:")).map((x) => x.slice(5));
    const cols = "id,google_place_id,photo_url,photo_credit,photo_license,photo_page";
    const rows = [
      ...(gids.length ? (await db.from("spots").select(cols).in("google_place_id", gids).not("photo_url", "is", null)).data ?? [] : []),
      ...(uids.length ? (await db.from("spots").select(cols).in("id", uids).not("photo_url", "is", null)).data ?? [] : []),
    ];
    const asked = new Set(ids);
    for (const r of rows) {
      const id = r.google_place_id && asked.has(r.google_place_id) ? r.google_place_id : `spot:${r.id}`;
      if (!asked.has(id)) continue;
      asked.delete(id);
      own.push({ id, cover: r.photo_url, by: r.photo_credit ?? null, license: r.photo_license ?? null, page: r.photo_page ?? null, own: true });
    }
    ids = ids.filter((x) => asked.has(x));
    if (!ids.length) return Response.json({ places: own }, { headers: cors });
  }

  meter(db);
  const level = (await budget(db)).google;
  if (level === "hard" || (cover && level !== "ok")) {
    return Response.json({ places: own, limited: true }, { headers: cors });
  }
  const photosOff = level !== "ok";

  // Belal 15.12.: Spots außerhalb des dale-Gebiets (München) nicht bei Google
  // nachschlagen. Unbekannte IDs (z. B. frische Suchtreffer) bleiben erlaubt.
  if (!full) {
    const gids = ids.filter((x) => !x.startsWith("spot:"));
    const uids = ids.filter((x) => x.startsWith("spot:")).map((x) => x.slice(5));
    const known = [
      ...(gids.length ? (await db.from("spots").select("id,google_place_id,lat,lng").in("google_place_id", gids)).data ?? [] : []),
      ...(uids.length ? (await db.from("spots").select("id,google_place_id,lat,lng").in("id", uids)).data ?? [] : []),
    ];
    const away = new Set<string>();
    for (const s of known) {
      if (s.lat == null || s.lng == null || (await inRegion(db, s.lat, s.lng))) continue;
      if (s.google_place_id) away.add(s.google_place_id);
      away.add(`spot:${s.id}`);
    }
    if (away.size) ids = ids.filter((x) => !away.has(x));
    if (!ids.length) return Response.json({ places: own, outside: true }, { headers: cors });
  }

  // OSM-Spots: Google-ID nachschlagen (Text Search, nur IDs = kostenlos).
  const googleId = new Map<string, string>();
  const spotIds = ids.filter((x) => x.startsWith("spot:")).map((x) => x.slice(5));
  if (spotIds.length) {
    const { data: rows } = await db.from("spots").select("id,google_place_id,name,lat,lng").in("id", spotIds);
    await Promise.all((rows ?? []).map(async (s) => {
      let g: string | null = s.google_place_id;
      if (!g && s.name && s.lat != null) {
        const r = await fetch("https://places.googleapis.com/v1/places:searchText", {
          method: "POST",
          headers: { "Content-Type": "application/json", "X-Goog-Api-Key": key, "X-Goog-FieldMask": "places.id" },
          body: JSON.stringify({
            textQuery: s.name, pageSize: 1, languageCode: "de", regionCode: "DE",
            locationBias: { circle: { center: { latitude: s.lat, longitude: s.lng }, radius: 150 } },
          }),
        });
        g = r.ok ? ((await r.json()).places?.[0]?.id ?? null) : null;
        // Gibt es die Google-ID schon an einem anderen Spot, scheitert das
        // Speichern (unique): dann nur für diese Antwort nutzen.
        if (g) await db.from("spots").update({ google_place_id: g }).eq("id", s.id).is("google_place_id", null);
      }
      if (g) googleId.set(`spot:${s.id}`, g);
    }));
  }

  const fetchOne = async (id: string) => {
    const gid = id.startsWith("spot:") ? googleId.get(id) : id;
    if (!gid) return { id, error: 404 };
    const res = await fetch(`https://places.googleapis.com/v1/places/${gid}?languageCode=de&regionCode=DE`, {
      headers: { "X-Goog-Api-Key": key, "X-Goog-FieldMask": full ? FULL : cover ? "id,photos" : CARD },
    });
    if (!res.ok) return { id, error: res.status };
    const p = await res.json();
    if (cover) {
      // Nur das Titelbild für Spot-Kacheln (kleine Auflösung).
      const ph: Photo | undefined = (p.photos ?? [])[0];
      if (!ph) return { id, cover: null };
      const r = await fetch(`https://places.googleapis.com/v1/${ph.name}/media?maxWidthPx=600&skipHttpRedirect=true&key=${key}`);
      if (!r.ok) return { id, cover: null };
      return { id, cover: (await r.json()).photoUri ?? null, by: ph.authorAttributions?.[0]?.displayName ?? null };
    }
    const out: Record<string, unknown> = {
      id,
      name: p.displayName?.text ?? null,
      type: p.primaryType ?? null,
      typeLabel: p.primaryTypeDisplayName?.text ?? null,
      shortAddress: p.shortFormattedAddress ?? null,
      lat: p.location?.latitude ?? null,
      lng: p.location?.longitude ?? null,
      rating: p.rating ?? null,
      ratingCount: p.userRatingCount ?? null,
      // Dauerhaft geschlossene Orte nie anzeigen (Belal 13.12.).
      closed: p.businessStatus === "CLOSED_PERMANENTLY",
      openNow: p.currentOpeningHours?.openNow ?? null,
      closesAt: p.currentOpeningHours?.nextCloseTime ?? null,
      opensAt: p.currentOpeningHours?.nextOpenTime ?? null,
    };
    if (out.closed) closedIds.push(id);
    if (full) {
      out.address = p.formattedAddress ?? null;
      out.hours = p.regularOpeningHours?.weekdayDescriptions ?? [];
      out.mapsUri = p.googleMapsUri ?? null;
      out.website = p.websiteUri ?? null;
      out.phone = p.internationalPhoneNumber ?? null;
      out.phoneLabel = p.nationalPhoneNumber ?? null;
      out.reservable = p.reservable ?? null;
      out.summary = p.editorialSummary?.text ?? null;
      // Die App zeigt diese Fotos seit dem Umbau der Spot-Seite nicht mehr an:
      // nur noch auf ausdrücklichen Wunsch laden (3 Foto-Abrufe je Aufruf gespart).
      const photos: Photo[] = photosOff || body.photos !== true ? [] : (p.photos ?? []).slice(0, 3);
      out.photos = (await Promise.all(photos.map(async (ph) => {
        const r = await fetch(
          `https://places.googleapis.com/v1/${ph.name}/media?maxWidthPx=1200&skipHttpRedirect=true&key=${key}`,
        );
        if (!r.ok) return null;
        const j = await r.json();
        return {
          url: j.photoUri,
          by: ph.authorAttributions?.[0]?.displayName ?? null,
          byUri: ph.authorAttributions?.[0]?.uri ?? null,
        };
      }))).filter(Boolean);
    }
    return out;
  };

  const closedIds: string[] = [];
  const places = [...own, ...(await Promise.all(ids.map(fetchOne)))];
  // Geschlossene Orte in der Datenbank ausblenden, damit sie nirgends mehr auftauchen.
  if (closedIds.length) {
    await db.from("spots").update({ hidden: true }).in("google_place_id", closedIds.filter((x) => !x.startsWith("spot:")));
    await db.from("spots").update({ hidden: true }).in("id", closedIds.filter((x) => x.startsWith("spot:")).map((x) => x.slice(5)));
  }
  await flush();
  return Response.json(photosOff ? { places, limited: true } : { places }, { headers: cors });
});
