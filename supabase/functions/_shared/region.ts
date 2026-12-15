// Gebiete, in denen dale läuft (Belal 15.12.: Start nur in München).
// Liest die Tabelle public.regions (live = true), merkt sie 10 Minuten.
// Ohne Tabelle gilt München: 25 km um den Marienplatz (gleich wie in der App,
// lib/app/data/regions.dart).
// deno-lint-ignore-file no-explicit-any
type Region = { id: string; lat: number; lng: number; radius_km: number };

const MUNICH: Region = { id: "muenchen", lat: 48.1374, lng: 11.5755, radius_km: 25 };
let cache: { at: number; list: Region[] } | null = null;

async function regions(db: any): Promise<Region[]> {
  if (cache && Date.now() - cache.at < 10 * 60 * 1000) return cache.list;
  let list: Region[] = [MUNICH];
  try {
    const { data, error } = await db.from("regions").select("id,lat,lng,radius_km").eq("live", true);
    if (!error && Array.isArray(data) && data.length) list = data as Region[];
  } catch { /* Tabelle fehlt: München */ }
  cache = { at: Date.now(), list };
  return list;
}

function km(a: number, b: number, c: number, d: number) {
  const r = 6371, rad = Math.PI / 180;
  const x = Math.sin(((c - a) * rad) / 2) ** 2 + Math.cos(a * rad) * Math.cos(c * rad) * Math.sin(((d - b) * rad) / 2) ** 2;
  return 2 * r * Math.asin(Math.sqrt(x));
}

/** Liegt der Punkt in einem freigeschalteten Gebiet? */
export async function inRegion(db: any, lat: number, lng: number): Promise<boolean> {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return false;
  return (await regions(db)).some((r) => km(r.lat, r.lng, lat, lng) <= Number(r.radius_km));
}

/** Mitte des ersten Gebiets (für Suchen ohne passenden Standort). */
export async function regionCenter(db: any): Promise<{ lat: number; lng: number }> {
  const r = (await regions(db))[0] ?? MUNICH;
  return { lat: Number(r.lat), lng: Number(r.lng) };
}
