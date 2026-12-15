// Holt Events in München von der Ticketmaster Discovery API und speichert sie als offizielle Events.
// Jeder Veranstaltungsort wird einmal über Google Places als Spot angelegt (nur place_id + Koordinaten),
// danach wird die Zuordnung aus vorhandenen Events wiederverwendet.
// Aufruf nur mit Header x-push-secret (Cron events-sync, täglich). Body optional:
// {"source": "all"|"destination_one"|"dale"|"ticketmaster", "lat": 48.137, "lng": 11.575, "radiusKm": 15, "days": 30, "dryRun": false}
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { budget, flush, meter } from "../_shared/budget.ts";
import { CURATED, VENUES, type Curated, type Hours } from "./curated.ts";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

type TmImage = { url: string; ratio?: string; width?: number };
type TmVenue = {
  id: string; name?: string;
  address?: { line1?: string }; city?: { name?: string }; postalCode?: string;
  location?: { latitude?: string; longitude?: string };
  /// destination.one ohne Ortsnamen, nur Straße: Google liefert dann oft
  /// irgendein Haus an der Adresse (Belal 15.12.: "Unterkunftsheim für Männer").
  addressOnly?: boolean;
};
type TmEvent = {
  id: string; name: string; url?: string; info?: string;
  dates?: { start?: { dateTime?: string; localDate?: string; localTime?: string; dateTBA?: boolean; timeTBA?: boolean }; status?: { code?: string } };
  images?: TmImage[];
  classifications?: { segment?: { name?: string }; genre?: { name?: string } }[];
  priceRanges?: { min?: number; currency?: string }[];
  _embedded?: { venues?: TmVenue[] };
};

function category(e: TmEvent): string {
  const seg = e.classifications?.[0]?.segment?.name ?? "";
  const genre = e.classifications?.[0]?.genre?.name ?? "";
  if (/comedy/i.test(genre)) return "comedy";
  if (/dance|electronic|club/i.test(genre)) return "party";
  if (seg === "Music") return "konzert";
  if (seg === "Sports") return "sport";
  if (seg === "Arts & Theatre" || seg === "Film") return "kultur";
  return "sonstiges";
}

function spotCategory(t: string | null | undefined): string {
  const x = String(t ?? "");
  if (/night_club|live_music|concert|event_venue/.test(x)) return "nightlife";
  if (/bar|pub/.test(x)) return "bar";
  if (/stadium|arena|sports|park/.test(x)) return "outdoor";
  if (/museum|gallery|theater|theatre|opera|cinema|performing_arts|cultural/.test(x)) return "culture";
  if (/restaurant|food/.test(x)) return "food";
  if (/cafe|coffee/.test(x)) return "cafe";
  return "other";
}

// Bestes Bild: 16:9, Breite 640–1200.
function pickImage(imgs: TmImage[] | undefined): string | null {
  if (!imgs?.length) return null;
  const wide = imgs.filter((i) => i.ratio === "16_9").sort((a, b) => (a.width ?? 0) - (b.width ?? 0));
  return (wide.find((i) => (i.width ?? 0) >= 640) ?? wide.at(-1) ?? imgs[0]).url;
}

function startOf(e: TmEvent): string | null {
  const s = e.dates?.start;
  if (!s || s.dateTBA) return null;
  if (s.dateTime) return s.dateTime;
  if (s.localDate) {
    // Ohne Uhrzeit: 20 Uhr Ortszeit als Platzhalter (Winterzeit +01:00 reicht für den Test).
    const t = s.localTime && !s.timeTBA ? s.localTime : "20:00:00";
    return new Date(`${s.localDate}T${t}+01:00`).toISOString();
  }
  return null;
}

const tmDate = (d: Date) => d.toISOString().replace(/\.\d{3}Z$/, "Z");

async function fetchTicketmaster(key: string, lat: number, lng: number, radiusKm: number, days: number): Promise<TmEvent[]> {
  const out: TmEvent[] = [];
  const now = new Date();
  const until = new Date(now.getTime() + days * 86400000);
  for (let page = 0; page < 5; page++) {
    const u = new URL("https://app.ticketmaster.com/discovery/v2/events.json");
    u.searchParams.set("apikey", key);
    u.searchParams.set("latlong", `${lat},${lng}`);
    u.searchParams.set("radius", String(radiusKm));
    u.searchParams.set("unit", "km");
    u.searchParams.set("locale", "de-de,*");
    u.searchParams.set("countryCode", "DE");
    u.searchParams.set("startDateTime", tmDate(now));
    u.searchParams.set("endDateTime", tmDate(until));
    u.searchParams.set("sort", "date,asc");
    u.searchParams.set("size", "200");
    u.searchParams.set("page", String(page));
    const r = await fetch(u);
    if (!r.ok) throw new Error(`Ticketmaster ${r.status}: ${(await r.text()).slice(0, 200)}`);
    const j = await r.json();
    out.push(...(j._embedded?.events ?? []));
    const total = j.page?.totalPages ?? 1;
    if (page + 1 >= total || (page + 1) * 200 >= 1000) break; // API liefert max. 1000 Treffer
    await new Promise((res) => setTimeout(res, 250)); // max. 5 Anfragen/Sekunde
  }
  return out;
}

// Veranstaltungsort -> Spot (Google Places). Gibt spot_id oder null zurück.
let googleLevel = "ok";

// Google-Treffer, die nie Veranstaltungsort eines öffentlichen Events sind
// (Belal 15.12.: Markt landete an einem Männerwohnheim).
const BAD_VENUE = /lodging|hotel|hostel|motel|guest_house|bed_and_breakfast|inn$|apartment|condominium|housing|dormitory|shelter|social_service|hospital|doctor|dentist|clinic|medical|physiotherap|pharmacy|police|government|city_hall|courthouse|post_office|insurance|real_estate|lawyer|storage|funeral|cemetery|school|kindergarten|preschool|corporate_office|consultant|accounting|bank|atm|parking|car_|gas_station|supermarket|grocery/;
// Nur-Adresse: Google muss einen öffentlichen Ort treffen, sonst lieber kein Spot.
const PUBLIC_VENUE = /plaza|square|market|tourist_attraction|park|garden|event_venue|cultural|community_center|church|museum|gallery|theater|theatre|concert|music|night_club|(^|_)bar(_|$)|(^|_)pub(_|$)|beer|restaurant|cafe|coffee|bakery|food_court|stadium|arena|sports|landmark|historical|monument|castle|palace|zoo|amusement|visitor_center|convention|exhibition|fairground|library|(^|_)art(_|$)|winery|brewery/;

async function venueSpot(gkey: string, v: TmVenue, known: Map<string, string>, maxKm = 1.0): Promise<string | null> {
  if (known.has(v.id)) return known.get(v.id)!;
  // Globales Kostenbudget (Belal 14.12.): ab "soft" keine neuen Orte bei Google suchen.
  if (googleLevel !== "ok") return null;
  const lat = Number(v.location?.latitude), lng = Number(v.location?.longitude);
  const q = [v.name, v.address?.line1, v.city?.name ?? "München"].filter(Boolean).join(", ");
  const body: Record<string, unknown> = { textQuery: q, languageCode: "de", regionCode: "DE", pageSize: 1 };
  if (Number.isFinite(lat) && Number.isFinite(lng) && lat !== 0) {
    body.locationBias = { circle: { center: { latitude: lat, longitude: lng }, radius: 500 } };
  }
  const r = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Goog-Api-Key": gkey, "X-Goog-FieldMask": "places.id,places.location,places.primaryType" },
    body: JSON.stringify(body),
  });
  if (!r.ok) { console.error("places", r.status, q); return null; }
  const p = (await r.json()).places?.[0];
  if (!p?.id) return null;
  const type = String(p.primaryType ?? "");
  if (BAD_VENUE.test(type) || (v.addressOnly && !PUBLIC_VENUE.test(type))) {
    console.warn("venue unpassend", q, type || "(ohne Typ)");
    return null;
  }
  // Treffer muss in der Nähe der Ticketmaster-Koordinaten liegen (sonst falscher Ort).
  if (Number.isFinite(lat) && lat !== 0 && p.location) {
    const dLat = (p.location.latitude - lat) * 111, dLng = (p.location.longitude - lng) * 74;
    if (Math.hypot(dLat, dLng) > maxKm) { console.warn("venue zu weit weg", q); return null; }
  }
  await db.from("spots").upsert({
    google_place_id: p.id, category: spotCategory(p.primaryType), city: "München",
    lat: p.location?.latitude ?? null, lng: p.location?.longitude ?? null, location_cached_at: new Date().toISOString(),
  }, { onConflict: "google_place_id", ignoreDuplicates: true });
  const { data } = await db.from("spots").select("id").eq("google_place_id", p.id).maybeSingle();
  const id = data?.id ?? null;
  if (id) known.set(v.id, id);
  return id;
}

// destination.one Open Data (frei, auch kommerziell; Lizenzen CC0 / CC BY / CC BY-SA je Eintrag).
type DoItem = {
  id: string; title: string; categories?: string[]; city?: string; street?: string; zip?: string; name?: string;
  texts?: { rel: string; type: string; value?: string }[];
  geo?: { main?: { latitude?: number; longitude?: number } };
  timeIntervals?: { start: string; end?: string; weekdays?: string[]; freq?: string; interval?: number; repeatUntil?: string }[];
  media_objects?: { rel?: string; type?: string; url?: string; license?: string; author?: string; source?: string }[];
  attributes?: { key: string; value: string }[];
  addresses?: { rel?: string; name?: string; web?: string }[];
  source?: { url?: string; value?: string };
};

async function fetchDestinationOne(lat: number, lng: number, radiusKm: number): Promise<DoItem[]> {
  const out: DoItem[] = [];
  for (let offset = 0; offset < 1000; offset += 200) {
    const u = new URL("https://meta.et4.de/rest.ashx/search/");
    u.searchParams.set("experience", "open-data");
    u.searchParams.set("type", "Event");
    u.searchParams.set("template", "ET2014A.json");
    u.searchParams.set("mkt", "de-DE");
    u.searchParams.set("latitude", String(lat));
    u.searchParams.set("longitude", String(lng));
    u.searchParams.set("distance", String(radiusKm * 1000));
    u.searchParams.set("limit", "200");
    u.searchParams.set("offset", String(offset));
    const r = await fetch(u);
    if (!r.ok) throw new Error(`destination.one ${r.status}: ${(await r.text()).slice(0, 200)}`);
    const j = await r.json();
    const items = (j.items ?? []) as DoItem[];
    out.push(...items);
    if (items.length < 200 || out.length >= (j.overallcount ?? 0)) break;
  }
  return out;
}

// Ortszeit München (mit Sommerzeit) für ein Datum.
function berlinParts(d: Date) {
  const f = new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Berlin", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23" });
  const p = Object.fromEntries(f.formatToParts(d).map((x) => [x.type, x.value]));
  const y = Number(p.year), mo = Number(p.month) - 1, day = Number(p.day), h = Number(p.hour), m = Number(p.minute);
  const off = Math.round((Date.UTC(y, mo, day, h, m) - Math.floor(d.getTime() / 60000) * 60000) / 60000);
  return { y, mo, d: day, h, m, off };
}

const DAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

// Nächster Termin ab jetzt (innerhalb von `days`). Laufende mehrtägige Events (Märkte) zählen ab heute.
type Occ = { start: Date; end: Date | null; hours?: Hours; seriesEnd?: Date };
const hhmm = (d: Date) => { const p = berlinParts(d); return `${String(p.h).padStart(2, "0")}:${String(p.m).padStart(2, "0")}`; };
const ISO: Record<string, number> = { Monday: 1, Tuesday: 2, Wednesday: 3, Thursday: 4, Friday: 5, Saturday: 6, Sunday: 7 };

function nextOccurrence(it: DoItem, days: number): Occ | null {
  const now = new Date(), until = new Date(now.getTime() + days * 86400000);
  let best: Occ | null = null;
  const hours: Hours = [];
  let seriesEnd: Date | null = null;
  const take = (start: Date, end: Date | null) => {
    if (start > until) return;
    if (!best || start < best.start) best = { start, end };
  };
  for (const t of it.timeIntervals ?? []) {
    const s = new Date(t.start), e = t.end ? new Date(t.end) : null;
    if (isNaN(s.getTime())) continue;
    const dur = e ? e.getTime() - s.getTime() : 0;
    if (!t.freq) {
      if (s >= now) take(s, e);
      else if (e && e > now) {
        // Läuft schon (z. B. Weihnachtsmarkt): heute zur gleichen Uhrzeit wie der erste Tag, sonst 10 Uhr.
        const local = berlinParts(s);
        const [hh, mm] = local.h === 0 && local.m === 0 ? [10, 0] : [local.h, local.m]; // 0 Uhr -> 10 Uhr
        const t0 = berlinParts(now);
        const today = new Date(Date.UTC(t0.y, t0.mo, t0.d, hh, mm) - t0.off * 60000);
        take(today < e ? today : now, e);
      }
      continue;
    }
    const stopAt = t.repeatUntil ? new Date(t.repeatUntil) : until;
    const step = (t.interval ?? 1);
    // Täglich/wöchentlich wiederkehrend mit Uhrzeit = Öffnungszeiten (z. B. Markt 11–21 Uhr).
    if ((t.freq === "Daily" || t.freq === "Weekly") && e && dur > 0 && dur < 86400000 && t.repeatUntil) {
      const wd = t.freq === "Weekly" && t.weekdays?.length ? t.weekdays.map((w) => ISO[w]).filter(Boolean) : [1, 2, 3, 4, 5, 6, 7];
      hours.push({ d: wd, from: hhmm(s), to: hhmm(e) });
      const last = berlinParts(stopAt), te = berlinParts(e);
      const endLast = berlinUtc(last.y, last.mo, last.d, te.h, te.m);
      const fin = te.h * 60 + te.m <= berlinParts(s).h * 60 + berlinParts(s).m ? new Date(endLast.getTime() + 86400000) : endLast;
      if (!seriesEnd || fin > seriesEnd) seriesEnd = fin;
    }
    for (let k = 0; k < 400; k++) {
      const d = new Date(s.getTime() + k * 86400000);
      if (d > stopAt || d > until) break;
      if (d.getTime() + dur < now.getTime()) continue;
      const ok = t.freq === "Daily" ? k % step === 0
        : t.freq === "Weekly" ? (t.weekdays?.length ? t.weekdays.includes(DAYS[d.getUTCDay()]) : k % (7 * step) === 0)
        : t.freq === "Monthly" ? d.getUTCDate() === s.getUTCDate()
        : k === 0;
      if (ok) { take(d, dur > 0 ? new Date(d.getTime() + dur) : null); break; }
    }
  }
  if (best && hours.length && seriesEnd) return { ...(best as Occ), hours, seriesEnd };
  return best;
}

// Ortszeit München -> UTC.
function berlinUtc(y: number, mo: number, d: number, h: number, m: number): Date {
  const guess = new Date(Date.UTC(y, mo, d, h, m));
  return new Date(guess.getTime() - berlinParts(guess).off * 60000);
}

function doCategory(cats: string[] | undefined): string {
  const c = (cats ?? []).join(" ").toLowerCase();
  if (/weihnachtsm|markt|flohm/.test(c)) return "markt";
  if (/führung|besichtigung|rundgang|tour/.test(c)) return "fuehrung";
  if (/konzert|musik/.test(c)) return "konzert";
  if (/fest|feier|volksfest/.test(c)) return "fest";
  if (/sport/.test(c)) return "sport";
  if (/party|club/.test(c)) return "party";
  if (/theater|ausstellung|museum|kultur|kunst|film|lesung/.test(c)) return "kultur";
  return "sonstiges";
}

function attr(it: DoItem, key: string) {
  return it.attributes?.find((a) => a.key === key)?.value ?? null;
}

const OPEN = /^(cc0|cc-?by(-?sa)?)/i;

function doRow(it: DoItem, spotId: string, days: number, now: string) {
  const occ = nextOccurrence(it, days);
  if (!occ) return null;
  const text = it.texts?.find((t) => t.rel === "details" && t.type === "text/plain")?.value
    ?? it.texts?.find((t) => t.rel === "teaser" && t.type === "text/plain")?.value ?? null;
  const note = it.texts?.find((t) => /anmerkung/i.test(t.rel) && t.value)?.value?.replace(/<[^>]+>/g, "") ?? null;
  const lic = attr(it, "license") ?? "";
  const img = (it.media_objects ?? []).find((m) => /image/.test(m.type ?? "image") && m.url && OPEN.test(m.license ?? ""));
  const origin = /bayerncloud/i.test(it.source?.url ?? "") ? "BayernCloud Tourismus" : (it.source?.value || "Tourismusdaten");
  const org = it.addresses?.find((a) => a.rel === "organizer" && (a.name || a.web));
  const parts = [`Daten: ${origin} über destination.one${lic ? ` (${lic})` : ""}`];
  if (img) parts.push(`Bild: ${img.author || img.source || "unbekannt"} (${img.license})`);
  const desc = [text, note].filter(Boolean).join("\n\n");
  const end = occ.seriesEnd ? occ.seriesEnd.toISOString() : occ.end && occ.end > occ.start ? occ.end.toISOString() : null;
  return {
    source: "destination_one",
    external_id: it.id,
    venue_external_id: null as string | null,
    spot_id: spotId,
    host_id: null,
    title: it.title.slice(0, 200),
    description: desc ? desc.slice(0, 1000) : null,
    starts_at: occ.start.toISOString(),
    ends_at: end,
    ticket_url: org?.web || null,
    image_url: img?.url ?? null,
    category: doCategory(it.categories),
    price_text: null,
    attribution: parts.join(" · "),
    hours: occ.hours ?? null,
    is_public: true,
    synced_at: now,
  };
}

// Ausstellungen will Belal nicht (12.12.): Kategorie Ausstellung/Museum oder ein einzelner Termin über
// mehr als 3 Tage, der kein Markt oder Fest ist.
function isExhibition(it: DoItem): boolean {
  if (/ausstellung|museum|exhibition/i.test((it.categories ?? []).join(" "))) return true;
  const cat = doCategory(it.categories);
  if (cat === "markt" || cat === "fest") return false;
  return (it.timeIntervals ?? []).some((t) => !t.freq && t.end && new Date(t.end).getTime() - new Date(t.start).getTime() > 3 * 86400000);
}

async function syncDestinationOne(gkey: string, lat: number, lng: number, radiusKm: number, days: number, dryRun: boolean) {
  const items = (await fetchDestinationOne(lat, lng, radiusKm))
    .filter((it) => OPEN.test(attr(it, "license") ?? "") && it.geo?.main?.latitude && !/\bonline\b/i.test(it.title) && !isExhibition(it));
  const now = new Date().toISOString();
  if (dryRun) {
    const rows = items.map((it) => doRow(it, "-", days, now)).filter(Boolean);
    return { fetched: items.length, upcoming: rows.length, sample: rows.slice(0, 10).map((r) => ({ t: r!.title, s: r!.starts_at, e: r!.ends_at, h: r!.hours, c: r!.category })),
      intervals: items.filter((it) => doCategory(it.categories) === "markt").slice(0, 4).map((it) => ({ t: it.title, i: it.timeIntervals })) };
  }
  const known = new Map<string, string>();
  const { data: prev } = await db.from("events").select("venue_external_id, spot_id")
    .eq("source", "destination_one").not("venue_external_id", "is", null).limit(5000);
  for (const r of prev ?? []) known.set(r.venue_external_id, r.spot_id);
  const rows = [];
  let noSpot = 0;
  for (const it of items) {
    const g = it.geo!.main!;
    const v: TmVenue = {
      id: `do:${(it.name || it.street || "").toLowerCase()}|${g.latitude!.toFixed(4)},${g.longitude!.toFixed(4)}`,
      name: it.name || it.street, address: { line1: it.street }, city: { name: it.city },
      location: { latitude: String(g.latitude), longitude: String(g.longitude) },
      addressOnly: !it.name,
    };
    if (!nextOccurrence(it, days)) continue;
    const spotId = await venueSpot(gkey, v, known);
    if (!spotId) { noSpot++; continue; }
    const row = doRow(it, spotId, days, now);
    if (row) rows.push({ ...row, venue_external_id: v.id });
  }
  let saved = 0;
  for (let i = 0; i < rows.length; i += 200) {
    const { error, count } = await db.from("events").upsert(rows.slice(i, i + 200), { onConflict: "source,external_id", count: "exact" });
    if (error) throw new Error(error.message);
    saved += count ?? 0;
  }
  // Was dieser Lauf nicht mehr geliefert hat (vorbei, abgesagt, jetzt ausgefiltert), fliegt raus.
  // Nur wenn der Abruf etwas geliefert hat, damit eine leere Antwort nicht alles löscht.
  let removed = 0;
  if (rows.length > 0) {
    const { count } = await db.from("events").delete({ count: "exact" }).eq("source", "destination_one").lt("synced_at", now);
    removed = count ?? 0;
  }
  return { fetched: items.length, upcoming: rows.length + noSpot, saved, noSpot, removed };
}

// dale-Tipps (curated.ts). Mehrtägige Events stehen jeden Tag drin: starts_at = heutige Öffnung
// (Cron läuft täglich), ends_at = Ende am letzten Tag, hours = Öffnungszeiten je Wochentag.
function hoursOn(h: Hours | undefined, y: number, mo: number, d: number) {
  if (!h?.length) return null;
  const wd = ((new Date(Date.UTC(y, mo, d)).getUTCDay() + 6) % 7) + 1;
  const e = h.find((x) => x.d.includes(wd));
  if (!e) return null;
  const [fh, fm] = e.from.split(":").map(Number), [th, tm] = e.to.split(":").map(Number);
  const open = berlinUtc(y, mo, d, fh, fm);
  let close = berlinUtc(y, mo, d, th, tm);
  if (close <= open) close = new Date(close.getTime() + 86400000);
  return { open, close };
}

function curatedRow(c: Curated, spotId: string, now: Date, stamp: string) {
  const [y, mo, d] = c.date.split("-").map(Number);
  const [ly, lmo, ld] = (c.until ?? c.date).split("-").map(Number);
  const t = berlinParts(now);
  const today = Date.UTC(t.y, t.mo, t.d), first = Date.UTC(y, mo - 1, d), last = Date.UTC(ly, lmo - 1, ld);
  if (last < today) return null; // vorbei
  let start: Date, end: Date | null = null;
  if (!c.until) {
    const [h, m] = (c.time ?? "00:00").split(":").map(Number);
    start = berlinUtc(y, mo - 1, d, h, m); // 0:00 = Uhrzeit noch offen, App zeigt nur das Datum
  } else {
    let day = Math.max(today, first);
    let open: Date | null = null;
    // Nächster Tag mit Öffnungszeit, an dem noch offen ist.
    for (; day <= last; day += 86400000) {
      const x = new Date(day);
      const o = hoursOn(c.hours, x.getUTCFullYear(), x.getUTCMonth(), x.getUTCDate());
      if (!c.hours) { open = berlinUtc(x.getUTCFullYear(), x.getUTCMonth(), x.getUTCDate(), 0, 0); break; }
      if (o && o.close > now) { open = o.open; break; }
    }
    if (!open) return null;
    start = open;
    const lastHours = hoursOn(c.hours, ly, lmo - 1, ld);
    end = lastHours ? lastHours.close : berlinUtc(ly, lmo - 1, ld, 23, 59);
  }
  return {
    source: "dale", external_id: c.id, venue_external_id: `dale:${c.venue}`, spot_id: spotId, host_id: null,
    title: c.title, description: c.note ?? null, starts_at: start.toISOString(), ends_at: end?.toISOString() ?? null,
    ticket_url: c.url ?? null, image_url: null, category: c.category, price_text: null, attribution: null,
    hours: c.hours ?? null, is_public: true, synced_at: stamp,
  };
}

async function syncDale(gkey: string, dryRun: boolean) {
  const now = new Date(), stamp = now.toISOString();
  if (dryRun) {
    return { entries: CURATED.length, sample: CURATED.map((c) => curatedRow(c, "-", now, stamp)).filter(Boolean).slice(0, 12)
      .map((r) => ({ t: r!.title, s: r!.starts_at, e: r!.ends_at })) };
  }
  const known = new Map<string, string>();
  const { data: prev } = await db.from("events").select("venue_external_id, spot_id").eq("source", "dale").limit(1000);
  for (const r of prev ?? []) known.set(r.venue_external_id, r.spot_id);
  const rows = [], noSpot: string[] = [];
  for (const c of CURATED) {
    const v = VENUES[c.venue];
    const spotId = await venueSpot(gkey, { id: `dale:${c.venue}`, name: v.q, location: { latitude: String(v.lat), longitude: String(v.lng) } }, known, 3);
    if (!spotId) { if (!noSpot.includes(c.venue)) noSpot.push(c.venue); continue; }
    const row = curatedRow(c, spotId, now, stamp);
    if (row) rows.push(row);
  }
  const { error, count } = await db.from("events").upsert(rows, { onConflict: "source,external_id", count: "exact" });
  if (error) throw new Error(error.message);
  let removed = 0;
  if (rows.length > 0) {
    const r = await db.from("events").delete({ count: "exact" }).eq("source", "dale").lt("synced_at", stamp);
    removed = r.count ?? 0;
  }
  return { saved: count ?? 0, noSpot, removed };
}

Deno.serve(async (req) => {
  meter(db);
  googleLevel = (await budget(db)).google;
  const res = await handle(req);
  await flush();
  return res;
});

async function handle(req: Request): Promise<Response> {
  const { data: ok } = await db.rpc("push_hook_ok", { s: req.headers.get("x-push-secret") ?? "" });
  if (ok !== true) return new Response("forbidden", { status: 403 });
  const key = Deno.env.get("TICKETMASTER_KEY");
  const gkey = Deno.env.get("GOOGLE_PLACES_KEY");

  let lat = 48.137, lng = 11.575, radiusKm = 15, days = 30, dryRun = false, source = "all";
  try {
    const b = await req.json();
    if (["destination_one", "ticketmaster", "dale", "all"].includes(b.source)) source = b.source;
    if (Number.isFinite(Number(b.lat)) && Number.isFinite(Number(b.lng))) { lat = Number(b.lat); lng = Number(b.lng); }
    if (Number.isFinite(Number(b.radiusKm))) radiusKm = Math.min(50, Math.max(1, Number(b.radiusKm)));
    if (Number.isFinite(Number(b.days))) days = Math.min(90, Math.max(1, Number(b.days)));
    dryRun = b.dryRun === true;
  } catch { /* Standardwerte */ }

  let d1: unknown = null, dale: unknown = null;
  if (source === "dale" || source === "all") {
    if (!gkey) return Response.json({ error: "GOOGLE_PLACES_KEY fehlt" }, { status: 500 });
    try { dale = await syncDale(gkey, dryRun); } catch (e) { dale = { error: String(e) }; }
    console.log("dale", dale);
    if (source === "dale") return Response.json(dale);
  }
  if (source === "destination_one" || source === "all") {
    if (!gkey) return Response.json({ error: "GOOGLE_PLACES_KEY fehlt" }, { status: 500 });
    try { d1 = await syncDestinationOne(gkey, lat, lng, radiusKm, days, dryRun); } catch (e) { d1 = { error: String(e) }; }
    console.log("destination_one", d1);
    if (source === "destination_one") return Response.json(d1);
    // "all": danach Ticketmaster, falls ein Schlüssel da ist.
    if (!key) return Response.json({ destination_one: d1, dale, ticketmaster: "kein TICKETMASTER_KEY" });
  }
  if (!key || !gkey) return Response.json({ error: "TICKETMASTER_KEY oder GOOGLE_PLACES_KEY fehlt" }, { status: 500 });
  const raw = await fetchTicketmaster(key, lat, lng, radiusKm, days);
  // Abgesagte raus, gleiche Veranstaltung (Name + Ort + Start) nur einmal.
  const seen = new Set<string>();
  const events = raw.filter((e) => {
    if (e.dates?.status?.code === "cancelled") return false;
    const v = e._embedded?.venues?.[0];
    const start = startOf(e);
    if (!v?.id || !start) return false;
    const k = `${e.name}|${v.id}|${start}`;
    if (seen.has(k)) return false;
    seen.add(k);
    return true;
  });
  if (dryRun) {
    return Response.json({
      fetched: raw.length, usable: events.length,
      venues: new Set(events.map((e) => e._embedded!.venues![0].id)).size,
      sample: events.slice(0, 10).map((e) => ({ name: e.name, start: startOf(e), venue: e._embedded!.venues![0].name, category: category(e) })),
    });
  }

  // Bekannte Orte aus früheren Läufen.
  const known = new Map<string, string>();
  const { data: prev } = await db.from("events").select("venue_external_id, spot_id")
    .eq("source", "ticketmaster").not("venue_external_id", "is", null).limit(5000);
  for (const r of prev ?? []) known.set(r.venue_external_id, r.spot_id);

  const rows = [];
  let noSpot = 0;
  const now = new Date().toISOString();
  for (const e of events) {
    const v = e._embedded!.venues![0];
    const spotId = await venueSpot(gkey, v, known);
    if (!spotId) { noSpot++; continue; }
    const price = e.priceRanges?.find((p) => Number.isFinite(p.min));
    rows.push({
      source: "ticketmaster",
      external_id: e.id,
      venue_external_id: v.id,
      spot_id: spotId,
      host_id: null,
      title: e.name.slice(0, 200),
      description: e.info ? e.info.slice(0, 1000) : null,
      starts_at: startOf(e),
      ticket_url: e.url ?? null,
      image_url: pickImage(e.images),
      category: category(e),
      price_text: price ? `ab ${Math.round(price.min!)} ${price.currency === "EUR" || !price.currency ? "€" : price.currency}` : null,
      is_public: true,
      synced_at: now,
    });
  }
  let saved = 0;
  for (let i = 0; i < rows.length; i += 200) {
    const { error, count } = await db.from("events").upsert(rows.slice(i, i + 200), { onConflict: "source,external_id", count: "exact" });
    if (error) { console.error("upsert", error.message); return Response.json({ error: error.message, saved }, { status: 500 }); }
    saved += count ?? 0;
  }
  // Abgesagte, die wir schon haben, entfernen.
  const cancelled = raw.filter((e) => e.dates?.status?.code === "cancelled").map((e) => e.id);
  if (cancelled.length) await db.from("events").delete().eq("source", "ticketmaster").in("external_id", cancelled);

  const res = { destination_one: d1, dale, fetched: raw.length, usable: events.length, saved, noSpot, venues: known.size, cancelled: cancelled.length };
  console.log("events-sync", res);
  return Response.json(res);
}
