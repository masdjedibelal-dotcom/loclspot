// Lädt Spot-Details live aus der Google Places API (New). Nichts davon wird gespeichert.
// Body: {"ids": ["<google_place_id>", ...], "level": "card" | "full"}
//  - card: Name, Art, Kurzadresse (Pro-SKU), bis zu 20 IDs pro Aufruf
//  - full: zusätzlich Bewertung, Öffnungszeiten, Links und bis zu 3 Fotos (1 ID)
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { guard } from "../_shared/guard.ts";
import { budget, flush, meter } from "../_shared/budget.ts";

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

  let body: { ids?: unknown; level?: unknown };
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
  meter(db);
  const level = (await budget(db)).google;
  if (level === "hard" || (cover && level !== "ok")) {
    return Response.json({ places: [], limited: true }, { headers: cors });
  }
  const photosOff = level !== "ok";
  const ids = (Array.isArray(body.ids) ? body.ids : [])
    .filter((x): x is string => typeof x === "string" && /^[A-Za-z0-9_-]{10,300}$/.test(x))
    .slice(0, full ? 1 : cover ? 12 : 20);
  if (!ids.length) return Response.json({ places: [] }, { headers: cors });

  const fetchOne = async (id: string) => {
    const res = await fetch(`https://places.googleapis.com/v1/places/${id}?languageCode=de&regionCode=DE`, {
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
      const photos: Photo[] = photosOff ? [] : (p.photos ?? []).slice(0, 3);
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
  const places = await Promise.all(ids.map(fetchOne));
  // Geschlossene Orte in der Datenbank ausblenden, damit sie nirgends mehr auftauchen.
  if (closedIds.length) await db.from("spots").update({ hidden: true }).in("google_place_id", closedIds);
  await flush();
  return Response.json(photosOff ? { places, limited: true } : { places }, { headers: cors });
});
