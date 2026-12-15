// dale-Redaktionsteam (Belal 15.12.): 20 klar gekennzeichnete Team-Profile statt 50 Demo-Bots.
// Belal 15.12. 13:32: Die Team-Profile sind einfach da. Sie halten sich verteilt an den besten Orten
// im Umkreis echter Nutzer auf (Check-in, "gerade hier") und sind fest in den dale-Gruppen.
// Sie posten NICHTS: keine Momente, keine Aktivitäten, keine Gruppen- oder Chat-Nachrichten,
// keine Zusagen. Einzige Ausnahme: Privatnachrichten bekommen einmal pro Woche einen festen ehrlichen Satz.
// Kennzeichnung: Name "… von dale", @dale.…, Bio "dale-Redaktion · …", in der App Abzeichen "dale Team".
// Kostet nichts: keine Google-Abfragen (Orte nur aus unserer Datenbank), kein Claude.
// Benutzt von supabase/functions/team (Cron) und supabase/functions/admin (Dashboard).
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export type Member = {
  key: string; // Nutzername ohne "dale."
  from: string; // heutiger Bot-Nutzername, der übernommen wird
  name: string; // Vorname
  focus: string; // Richtung, steht in der Bio
  interests: string[];
  group?: string; // Hauptgruppe (dale-Gruppe)
  lists?: string[]; // Teile von dale-Listentiteln: dort hält sich die Person bevorzugt auf
  kinds?: string[]; // bevorzugte Ortsarten (spots.kind)
  nameLike?: string[]; // optional: Ortsname enthält eins davon
};

export const ROSTER: Member[] = [
  { key: "finn", from: "finn.sendling", name: "Finn", focus: "Laufen", interests: ["Laufen"], group: "Laufen an der Isar",
    lists: ["Laufstrecken"], kinds: ["park"] },
  { key: "lukas", from: "lukas.schwabing", name: "Lukas", focus: "Fitness", interests: ["Fitness"], group: "Laufen an der Isar",
    kinds: ["gym"] },
  { key: "julia", from: "julia.giesing", name: "Julia", focus: "Bouldern", interests: ["Bouldern"], group: "Bouldern & danach was trinken",
    lists: ["Bouldern"], kinds: ["climbing_gym"] },
  { key: "max", from: "max.schwabing", name: "Max", focus: "Padel & Tennis", interests: ["Padel & Tennis"], group: "Padel & Tennis",
    kinds: ["sports_complex"], nameLike: ["padel", "tennis"] },
  { key: "hannah", from: "hannah.maxvorstadt", name: "Hannah", focus: "Yoga & Sauna", interests: ["Yoga", "Baden & Sauna"], group: "Seen, Baden & Sauna",
    kinds: ["gym", "sports_complex"], nameLike: ["yoga", "sauna", "therme", "bad"] },
  { key: "ben", from: "ben.surf", name: "Ben", focus: "Kicken & Volleyball", interests: ["Ballsport"], group: "Kicken & Volleyball",
    kinds: ["sports_complex", "park"] },
  { key: "paul", from: "paul.laeuft", name: "Paul", focus: "Berge & Rad", interests: ["Wandern", "Radfahren"], group: "Wandern & Berge",
    lists: ["Seen mit der S-Bahn"], kinds: ["park"] },
  { key: "jonas", from: "jonas.isar", name: "Jonas", focus: "Isar & Seen", interests: ["Picknick & Park", "Baden & Sauna"], group: "Seen, Baden & Sauna",
    lists: ["Sommerabend an der Isar", "Sonne tanken", "Seen mit der S-Bahn"], kinds: ["park", "garden"] },
  { key: "lena", from: "lena.brunch", name: "Lena", focus: "Kaffee & Brunch", interests: ["Kaffee", "Brunch"], group: "Kaffee & Brunch",
    lists: ["Brunch", "Richtig guter Kaffee", "Kaffee und Kuchen"], kinds: ["cafe", "coffee_shop"] },
  { key: "mira", from: "mira.eats", name: "Mira", focus: "Essen gehen", interests: ["Essen gehen"], group: "Essen gehen",
    lists: ["Pizza & Pasta", "Tapas", "Pho, Ramen", "Günstig und richtig gut", "Vegetarisch", "Zum Teilen"], kinds: ["restaurant"] },
  { key: "sophie", from: "sophie.west", name: "Sophie", focus: "Wein & Afterwork", interests: ["Wein & Drinks"], group: "Afterwork & Drinks",
    lists: ["Weinbars", "Bars, über die München", "Kneipen"], kinds: ["bar"] },
  { key: "leon", from: "leon.west", name: "Leon", focus: "Clubbing", interests: ["Clubbing", "Tanzen"], group: "Afterwork & Drinks",
    kinds: ["night_club"] },
  { key: "jakob", from: "jakob.au", name: "Jakob", focus: "Konzerte", interests: ["Konzerte"], group: "Kultur, Kino & Comedy",
    kinds: ["live_music_venue", "night_club", "performing_arts_theater"] },
  { key: "clara", from: "clara.kultur", name: "Clara", focus: "Ausstellungen", interests: ["Ausstellungen"], group: "Kultur, Kino & Comedy",
    lists: ["Regentag"], kinds: ["museum", "art_gallery"] },
  { key: "sarah", from: "sarah.bogenhausen", name: "Sarah", focus: "Kino & Comedy", interests: ["Kino", "Comedy & Open Mic"], group: "Kultur, Kino & Comedy",
    kinds: ["movie_theater", "performing_arts_theater"] },
  { key: "lea", from: "lea.brunch", name: "Lea", focus: "Spieleabend & Pub-Quiz", interests: ["Pub-Quiz & Spieleabend"], group: "Spieleabend & Pub-Quiz",
    lists: ["Spieleabend", "Kneipen"], kinds: ["pub", "bar"] },
  { key: "nina", from: "nina.markt", name: "Nina", focus: "Flohmarkt & Vintage", interests: ["Flohmarkt & Vintage"], group: "Neu in der Stadt",
    lists: ["Perfekter Sonntag", "Glockenbach", "Giesing"], kinds: ["cafe"] },
  { key: "tom", from: "tom.nachts", name: "Tom", focus: "Biergarten", interests: ["Biergarten"], group: "Afterwork & Drinks",
    lists: ["Biergärten", "Kneipen"], kinds: ["beer_garden", "pub"] },
  { key: "aylin", from: "aylin.kaffee", name: "Aylin", focus: "Töpfern & Workshops", interests: ["Töpfern & Workshops"], group: "Neu in der Stadt",
    kinds: ["cultural_center", "art_gallery"] },
  { key: "david", from: "david.neu", name: "David", focus: "Neu in München", interests: ["Wein & Drinks", "Essen gehen"], group: "Neu in der Stadt",
    lists: ["Erstes Wochenende", "Allein hingehen", "Leute kennenlernen"], kinds: ["bar", "pub"] },
];

const WOMEN = new Set(["lena", "mira", "aylin", "sophie", "clara", "julia", "hannah", "sarah", "lea", "nina"]);
export const DM_REPLY = "Hallo! Hier schreibt die dale-Redaktion. Dieses Profil gehört zum dale-Team und beantwortet keine Privatnachrichten. Fragen oder Ideen gern an hallo@daleapp.de.";
export const bio = (m: Member) => `dale-Redaktion · ${m.focus}. Wir sind dort, wo in München gerade was los ist.`;
export const displayName = (m: Member) => `${m.name} von dale`;
export const username = (m: Member) => `dale.${m.key}`;
export const byKey = (k: string) => ROSTER.find((m) => m.key === k);

const hash = (s: string) => { let h = 2166136261; for (const c of s) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return h >>> 0; };

/** Gruppen einer Person: Hauptgruppe, zwei weitere feste (gestreut), Frauen auch "Nur für Frauen". */
export function groupsFor(m: Member, all: string[]): string[] {
  const out = new Set<string>();
  if (m.group && all.includes(m.group)) out.add(m.group);
  const rest = all.filter((g) => g !== m.group && g !== "Nur für Frauen").sort((a, b) => hash(m.key + a) - hash(m.key + b));
  for (const g of rest.slice(0, 2)) out.add(g);
  if (WOMEN.has(m.key) && all.includes("Nur für Frauen")) out.add("Nur für Frauen");
  return [...out];
}

// ---------- Zeit (Europe/Berlin) ----------
export function berlinHour(d = new Date()) {
  return Number(new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Berlin", hour: "2-digit", hour12: false }).format(d)) % 24;
}
/** Welche Ortsarten zu welcher Uhrzeit offen und plausibel sind. Nachts (1 bis 7 Uhr) niemand unterwegs. */
export function categoriesAt(h: number): string[] {
  if (h >= 1 && h < 7) return [];
  if (h < 1 || h >= 22) return ["bar", "nightlife"];
  if (h < 11) return ["cafe", "outdoor", "sport"];
  if (h < 14) return ["cafe", "food", "outdoor", "culture", "sport"];
  if (h < 18) return ["cafe", "outdoor", "culture", "sport"];
  if (h < 22) return ["food", "bar", "sport", "culture"];
  return ["bar", "nightlife"];
}
const isFood = (k: string) => k === "restaurant" || k.endsWith("_restaurant");
/** Feiner als die Kategorie: passt diese Ortsart zu dieser Uhrzeit und Jahreszeit? */
export function kindFits(kind: string | null, h: number, month = new Date().getMonth() + 1): boolean {
  if (!kind) return false;
  const winter = month <= 3 || month >= 11;
  if (kind === "beer_garden" && winter) return false;
  if (h >= 7 && h < 11) return ["cafe", "coffee_shop", "bakery", "park", "gym", "climbing_gym"].includes(kind);
  if (h >= 11 && h < 14) return isFood(kind) || ["cafe", "coffee_shop", "park", "beer_garden", "museum", "art_gallery", "gym"].includes(kind);
  if (h >= 14 && h < 18) return ["cafe", "coffee_shop", "park", "garden", "beer_garden", "museum", "art_gallery", "climbing_gym", "sports_complex", "ice_cream_shop", "cultural_center"].includes(kind)
    && !(winter && kind === "ice_cream_shop");
  if (h >= 18 && h < 22) return isFood(kind) || ["bar", "pub", "beer_garden", "climbing_gym", "gym", "movie_theater", "performing_arts_theater", "live_music_venue", "cultural_center"].includes(kind);
  if (h >= 22 || h < 1) return ["bar", "pub", "night_club", "live_music_venue"].includes(kind);
  return false;
}

// ---------- Wo sind echte Leute? ----------
// Start-Viertel (lib/app/data/start_areas.dart) immer, dazu grob gerundete Standorte aktiver Geräte (24 h).
// Die Positionen bleiben auf dem Server und werden nur auf ca. 1 km gerundet als Mittelpunkt benutzt.
const START: [number, number][] = [[48.155, 11.575], [48.131, 11.572], [48.129, 11.596]];
export async function centers(db: SupabaseClient, team: string[]): Promise<[number, number][]> {
  const since = new Date(Date.now() - 24 * 3600e3).toISOString();
  const { data } = await db.from("push_devices").select("user_id,last_lat,last_lng").gte("seen_at", since).not("last_lat", "is", null).limit(500);
  const seen = new Map<string, [number, number]>();
  for (const c of START) seen.set(c.join(), c);
  const skip = new Set(team);
  for (const d of data ?? []) {
    if (skip.has(d.user_id)) continue;
    const c: [number, number] = [Math.round(d.last_lat * 100) / 100, Math.round(d.last_lng * 100) / 100];
    // nur München (ca. 25 km um Marienplatz)
    if (Math.abs(c[0] - 48.137) > 0.23 || Math.abs(c[1] - 11.575) > 0.34) continue;
    seen.set(c.join(), c);
  }
  return [...seen.values()].slice(0, 12);
}

// ---------- Beste Orte ----------
type Spot = { id: string; name: string; lat: number; lng: number; category: string; kind: string | null; fame: number | null };
const COLS = "id,name,lat,lng,category,kind,fame";
const near = (s: { lat: number; lng: number }, c: [number, number]) => Math.abs(s.lat - c[0]) <= 0.0135 && Math.abs(s.lng - c[1]) <= 0.02; // ca. 1,5 km
async function bestSpots(db: SupabaseClient, c: [number, number], cats: string[]): Promise<Spot[]> {
  const { data } = await db.from("spots").select(COLS)
    .eq("hidden", false).not("name", "is", null).in("category", cats).gte("fame", 2)
    .gte("lat", c[0] - 0.0135).lte("lat", c[0] + 0.0135).gte("lng", c[1] - 0.02).lte("lng", c[1] + 0.02)
    .order("fame", { ascending: false }).limit(150);
  return (data ?? []) as Spot[];
}
/** Orte aus den dale-Listen (kuratiert = die guten), je Liste mit Titel. */
async function listSpots(db: SupabaseClient): Promise<{ titles: Map<string, string[]>; spots: Spot[] }> {
  const { data: dale } = await db.from("profiles").select("id").eq("username", "dale").maybeSingle();
  const { data } = await db.from("lists").select("title,spots:list_spots(spot:spots(" + COLS + ",hidden))").eq("owner_id", dale?.id ?? "");
  const titles = new Map<string, string[]>();
  const spots = new Map<string, Spot>();
  for (const l of (data ?? []) as any[]) {
    const ss = (l.spots ?? []).map((x: any) => x.spot).filter((x: any) => x && x.name && !x.hidden);
    titles.set(String(l.title).toLowerCase(), ss.map((x: any) => x.id));
    for (const x of ss) spots.set(x.id, x);
  }
  return { titles, spots: [...spots.values()] };
}

// ---------- Zustand ----------
export type TeamRow = { user_id: string; key: string; active: boolean; spot_id: string | null; since: string | null };
export async function teamRows(db: SupabaseClient): Promise<TeamRow[]> {
  const { data, error } = await db.from("team_members").select("user_id,key,active,spot_id,since");
  if (error) throw new Error(`team_members: ${error.message}`);
  return (data ?? []) as TeamRow[];
}
export async function teamPaused(db: SupabaseClient) {
  const { data } = await db.from("team_settings").select("paused").eq("id", 1).maybeSingle();
  return !!data?.paused;
}

async function checkOut(db: SupabaseClient, r: TeamRow) {
  if (r.spot_id) await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", r.user_id).eq("spot_id", r.spot_id);
  await db.from("team_members").update({ spot_id: null, since: null }).eq("user_id", r.user_id);
}
async function checkIn(db: SupabaseClient, r: TeamRow, spotId: string) {
  if (r.spot_id && r.spot_id !== spotId) await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", r.user_id).eq("spot_id", r.spot_id);
  const now = new Date().toISOString();
  await db.from("spot_visits").upsert({ user_id: r.user_id, spot_id: spotId, last_visit_at: now, checked_in_at: now }, { onConflict: "user_id,spot_id" });
  await db.from("team_members").update({ spot_id: spotId, since: now }).eq("user_id", r.user_id);
}

/** Alle checken aus (Pause, nachts, abgeschaltet). */
export async function checkOutAll(db: SupabaseClient, rows?: TeamRow[]) {
  for (const r of rows ?? await teamRows(db)) if (r.spot_id) await checkOut(db, r);
}

/**
 * Cron alle 30 Min: jede aktive Person bleibt 60 bis 110 Min an einem Ort, dann zieht sie weiter.
 * Orte: die besten (Bekanntheit, dale-Listen) im Umkreis von ca. 1,5 km um echte Nutzer und Start-Viertel,
 * passend zur Uhrzeit und bevorzugt zur Richtung der Person. Höchstens 2 Team-Profile am selben Ort.
 */
export async function tick(db: SupabaseClient) {
  const rows = await teamRows(db);
  const out: any = { dms: await answerDms(db, rows.map((r) => r.user_id)), moved: [] as string[], out: 0 };
  const cats = categoriesAt(berlinHour());
  const paused = await teamPaused(db);
  for (const r of rows) if (r.spot_id && (paused || !r.active || !cats.length)) { await checkOut(db, r); out.out++; }
  if (paused) return { ...out, paused: true };
  if (!cats.length) return { ...out, skipped: "Nachtruhe" };
  const h = berlinHour();
  const cs = await centers(db, rows.map((r) => r.user_id));
  const { titles, spots: curated } = await listSpots(db);
  const curatedIds = new Set(curated.map((x) => x.id));
  const pool = new Map<string, Spot>();
  const names = new Set<string>();
  const add = (x: Spot) => {
    const n = x.name.toLowerCase();
    if (!kindFits(x.kind, h) || names.has(n)) return;
    names.add(n); pool.set(x.id, x);
  };
  for (const x of curated) if (cs.some((c) => near(x, c))) add(x);
  for (const c of cs) for (const x of await bestSpots(db, c, cats)) add(x);
  const spots = [...pool.values()];
  if (!spots.length) return { ...out, skipped: "keine Orte" };
  const load = new Map<string, number>();
  for (const r of rows) if (r.spot_id && r.active) load.set(r.spot_id, (load.get(r.spot_id) ?? 0) + 1);
  for (const r of rows.filter((x) => x.active).sort(() => Math.random() - 0.5)) {
    const stay = 60 + (hash(r.key + (r.since ?? "")) % 50); // 60 bis 110 Min.
    const cur = r.spot_id ? pool.get(r.spot_id) : null;
    if (cur && r.since && Date.now() - Date.parse(r.since) < stay * 60e3) continue; // bleibt noch
    const m = byKey(r.key);
    const favIds = new Set(m?.lists?.flatMap((t) => [...titles.entries()].filter(([k]) => k.includes(t.toLowerCase())).flatMap(([, v]) => v)) ?? []);
    const score = (s: Spot) => (favIds.has(s.id) ? 50 : 0) + (curatedIds.has(s.id) ? 25 : 0) + (m?.kinds?.includes(s.kind ?? "") ? 30 : 0)
      + (m?.nameLike?.some((w) => s.name.toLowerCase().includes(w)) ? 30 : 0) + (s.fame ?? 0) / 10 + Math.random() * 25;
    const free = spots.filter((s) => s.id !== r.spot_id && (load.get(s.id) ?? 0) < 2);
    if (!free.length) continue;
    const best = free.sort((a, b) => score(b) - score(a))[0];
    if (r.spot_id) load.set(r.spot_id, Math.max(0, (load.get(r.spot_id) ?? 1) - 1));
    await checkIn(db, r, best.id);
    load.set(best.id, (load.get(best.id) ?? 0) + 1);
    out.moved.push(`${r.key}: ${best.name}`);
  }
  out.centers = cs.length; out.spots = spots.length;
  return out;
}

/** Feste ehrliche Antwort auf Privatnachrichten an Team-Profile (höchstens einmal pro Person und Woche). */
export async function answerDms(db: SupabaseClient, team: string[]) {
  if (!team.length) return 0;
  const since = new Date(Date.now() - 2 * 86400e3).toISOString();
  const { data: inc } = await db.from("direct_messages").select("sender_id,recipient_id,created_at")
    .in("recipient_id", team).gte("created_at", since).order("created_at", { ascending: false }).limit(200);
  const set = new Set(team);
  const pairs = new Set<string>();
  for (const m of inc ?? []) if (!set.has(m.sender_id)) pairs.add(`${m.recipient_id}|${m.sender_id}`);
  let n = 0;
  const week = new Date(Date.now() - 7 * 86400e3).toISOString();
  for (const k of pairs) {
    const [t, human] = k.split("|");
    const { count } = await db.from("direct_messages").select("id", { count: "exact", head: true })
      .eq("sender_id", t).eq("recipient_id", human).eq("body", DM_REPLY).gte("created_at", week);
    if ((count ?? 0) > 0) continue;
    await db.from("direct_messages").insert({ sender_id: t, recipient_id: human, body: DM_REPLY });
    n++;
  }
  return n;
}
