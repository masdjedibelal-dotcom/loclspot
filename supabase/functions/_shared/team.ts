// dale-Redaktionsteam (Belal 15.12.): 20 klar gekennzeichnete Team-Profile statt 50 Demo-Bots.
// Jede Person steht für eine beliebte Richtung und lädt zu Aktivitäten ein.
// Regeln (Ehrlichkeit/Apple): Name "… von dale", @dale.…, Bio "dale-Redaktion · …".
// Keine Check-ins, keine Schein-Zusagen, keine Momente, DMs nur mit festem ehrlichen Satz.
// Kostet nichts: keine Google-Abfragen (Orte nur aus unserer Datenbank), kein Claude.
// Benutzt von supabase/functions/team (Cron) und supabase/functions/admin (Dashboard).
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export type Slot = { days: number[]; at: string }; // days: 0=So … 6=Sa, at: "HH:MM" Berliner Zeit
export type Member = {
  key: string; // Nutzername ohne "dale."
  from: string; // heutiger Bot-Nutzername, der übernommen wird
  name: string; // Vorname
  focus: string; // Richtung, steht in der Bio
  interests: string[];
  activity: string; // eins aus meetupActivities der App
  group?: string; // Name der passenden dale-Gruppe
  lists?: string[]; // Teile von dale-Listentiteln, aus denen Orte kommen
  kinds?: string[]; // sonst: Ortsarten (spots.kind)
  nameLike?: string[]; // optional: Ortsname muss eins davon enthalten
  slots: Slot[];
  spots?: number; // gesuchte Plätze
  notes: string[]; // Ort und Zeit zeigt die Karte selbst ({ort} wäre möglich)
};

const WE = [6, 0], WD = [1, 2, 3, 4, 5];
export const ROSTER: Member[] = [
  { key: "finn", from: "finn.sendling", name: "Finn", focus: "Laufen", interests: ["Laufen"], activity: "Laufen", group: "Laufen an der Isar",
    lists: ["Laufstrecken"], kinds: ["park"], slots: [{ days: [6], at: "10:00" }, { days: [2, 4], at: "18:30" }], spots: 8,
    notes: ["Lockere Runde, etwa 5 bis 7 km. Jedes Tempo ist willkommen.", "Feierabendlauf, danach gern noch was trinken.", "Samstagsrunde, gemütlich und ohne Uhrstress."] },
  { key: "lukas", from: "lukas.schwabing", name: "Lukas", focus: "Fitness", interests: ["Fitness"], activity: "Fitness", group: "Laufen an der Isar",
    kinds: ["gym"], slots: [{ days: [1, 3], at: "18:30" }, { days: [6], at: "11:00" }], spots: 4,
    notes: ["Zusammen trainieren. Gemeinsam fällt der Anfang leichter.", "Workout, danach Shake oder Bier, je nach Laune."] },
  { key: "julia", from: "julia.giesing", name: "Julia", focus: "Bouldern", interests: ["Bouldern"], activity: "Bouldern", group: "Bouldern & danach was trinken",
    lists: ["Bouldern"], kinds: ["climbing_gym"], slots: [{ days: [2, 4], at: "19:00" }, { days: [0], at: "14:00" }], spots: 5,
    notes: ["Bouldern, Anfänger ausdrücklich willkommen.", "Ein paar Routen, danach was trinken gehen.", "Sonntags-Session, ganz entspannt."] },
  { key: "max", from: "max.schwabing", name: "Max", focus: "Padel & Tennis", interests: ["Padel & Tennis"], activity: "Padel", group: "Padel & Tennis",
    kinds: ["sports_complex"], nameLike: ["padel", "tennis"], slots: [{ days: [3], at: "19:00" }, { days: [6], at: "12:00" }], spots: 3,
    notes: ["Padel-Doppel, es fehlen noch Mitspieler.", "Ein Match, Niveau egal, Hauptsache Spaß."] },
  { key: "hannah", from: "hannah.maxvorstadt", name: "Hannah", focus: "Yoga & Sauna", interests: ["Yoga", "Baden & Sauna"], activity: "Yoga", group: "Seen, Baden & Sauna",
    kinds: ["gym", "sports_complex"], nameLike: ["yoga", "sauna", "therme", "bad"], slots: [{ days: [0], at: "10:30" }, { days: [3], at: "19:00" }], spots: 5,
    notes: ["Yoga und danach Tee. Auch für Einsteiger.", "Runterkommen nach der Woche. Wer mag, kommt mit."] },
  { key: "ben", from: "ben.surf", name: "Ben", focus: "Kicken & Volleyball", interests: ["Ballsport"], activity: "Fußball", group: "Kicken & Volleyball",
    kinds: ["sports_complex", "park"], slots: [{ days: [4], at: "18:30" }, { days: [6], at: "14:00" }], spots: 8,
    notes: ["Lockeres Kicken, es fehlen noch Leute.", "Freizeitkick, Teams werden vor Ort gemischt."] },
  { key: "paul", from: "paul.laeuft", name: "Paul", focus: "Berge & Rad", interests: ["Wandern", "Radfahren"], activity: "Sonstiges", group: "Wandern & Berge",
    lists: ["Seen mit der S-Bahn"], kinds: ["park"], slots: [{ days: WE, at: "08:30" }], spots: 6,
    notes: ["Raus aus der Stadt, Anreise mit der S-Bahn.", "Tagesausflug, Brotzeit mitbringen."] },
  { key: "jonas", from: "jonas.isar", name: "Jonas", focus: "Isar & Seen", interests: ["Picknick & Park", "Baden & Sauna"], activity: "Sonstiges", group: "Seen, Baden & Sauna",
    lists: ["Sommerabend an der Isar", "Sonne tanken", "Seen mit der S-Bahn"], kinds: ["park", "garden"], slots: [{ days: WE, at: "14:00" }, { days: [3], at: "18:00" }], spots: 8,
    notes: ["Picknick, Decke und Snacks mitbringen.", "Spaziergang, danach irgendwo aufwärmen."] },
  { key: "lena", from: "lena.brunch", name: "Lena", focus: "Kaffee & Brunch", interests: ["Kaffee", "Brunch"], activity: "Kaffee", group: "Kaffee & Brunch",
    lists: ["Brunch", "Richtig guter Kaffee", "Kaffee und Kuchen"], kinds: ["cafe", "coffee_shop"], slots: [{ days: WE, at: "11:00" }, { days: [3], at: "16:00" }], spots: 4,
    notes: ["Brunch in großer Runde. Wer hat Lust?", "Kaffee und Kuchen, einfach quatschen.", "Wochenend-Brunch, komm einfach dazu."] },
  { key: "mira", from: "mira.eats", name: "Mira", focus: "Essen gehen", interests: ["Essen gehen"], activity: "Ausgehen", group: "Essen gehen",
    lists: ["Pizza & Pasta", "Tapas", "Pho, Ramen", "Günstig und richtig gut", "Vegetarisch", "Zum Teilen"], kinds: ["restaurant"], slots: [{ days: [2, 4], at: "19:30" }, { days: [5], at: "19:00" }], spots: 5,
    notes: ["Zusammen essen, wir bestellen zum Teilen.", "Neuen Lieblingsladen testen. Kommst du mit?", "Essen in kleiner Runde, gute Gespräche."] },
  { key: "sophie", from: "sophie.west", name: "Sophie", focus: "Wein & Afterwork", interests: ["Wein & Drinks"], activity: "Ausgehen", group: "Afterwork & Drinks",
    lists: ["Weinbars", "Bars, über die München", "Kneipen"], kinds: ["bar"], slots: [{ days: [3, 4], at: "18:30" }], spots: 6,
    notes: ["Afterwork, komm direkt aus dem Büro vorbei.", "Ein Glas Wein, ganz ohne Plan."] },
  { key: "leon", from: "leon.west", name: "Leon", focus: "Clubbing", interests: ["Clubbing", "Tanzen"], activity: "Tanzen", group: "Afterwork & Drinks",
    kinds: ["night_club"], slots: [{ days: [5, 6], at: "23:00" }], spots: 6,
    notes: ["Tanzen gehen, Treffpunkt kurz davor am Eingang.", "Nachts tanzen. Wer will mit rein?"] },
  { key: "jakob", from: "jakob.au", name: "Jakob", focus: "Konzerte", interests: ["Konzerte"], activity: "Ausgehen", group: "Kultur, Kino & Comedy",
    kinds: ["live_music_venue", "night_club", "performing_arts_theater"], slots: [{ days: [4, 5], at: "20:00" }], spots: 4,
    notes: ["Live-Musik. Wer kommt mit?", "Konzertabend, vorher ein Getränk in der Nähe."] },
  { key: "clara", from: "clara.kultur", name: "Clara", focus: "Ausstellungen", interests: ["Ausstellungen"], activity: "Sonstiges", group: "Kultur, Kino & Comedy",
    lists: ["Regentag"], kinds: ["museum", "art_gallery"], slots: [{ days: [0], at: "11:00" }, { days: [4], at: "18:00" }], spots: 5,
    notes: ["Zusammen in die Ausstellung, danach Kaffee.", "Gemeinsam schauen, danach drüber reden."] },
  { key: "sarah", from: "sarah.bogenhausen", name: "Sarah", focus: "Kino & Comedy", interests: ["Kino", "Comedy & Open Mic"], activity: "Sonstiges", group: "Kultur, Kino & Comedy",
    kinds: ["movie_theater", "performing_arts_theater"], slots: [{ days: [2, 5], at: "20:00" }], spots: 4,
    notes: ["Kinoabend, den Film suchen wir zusammen aus.", "Comedy oder Kino, danach noch was trinken."] },
  { key: "lea", from: "lea.brunch", name: "Lea", focus: "Spieleabend & Pub-Quiz", interests: ["Pub-Quiz & Spieleabend"], activity: "Brettspiele", group: "Spieleabend & Pub-Quiz",
    lists: ["Spieleabend", "Kneipen"], kinds: ["pub", "bar"], slots: [{ days: [1, 3], at: "19:30" }], spots: 5,
    notes: ["Pub-Quiz im Team. Komm dazu.", "Spieleabend, es fehlen noch Mitspieler."] },
  { key: "nina", from: "nina.markt", name: "Nina", focus: "Flohmarkt & Vintage", interests: ["Flohmarkt & Vintage"], activity: "Sonstiges", group: "Neu in der Stadt",
    lists: ["Perfekter Sonntag", "Glockenbach", "Giesing"], kinds: ["cafe"], slots: [{ days: [6], at: "10:30" }], spots: 4,
    notes: ["Flohmarkt und Vintage-Läden, danach Kaffee.", "Samstagsrunde über Märkte und Vintage-Läden."] },
  { key: "tom", from: "tom.nachts", name: "Tom", focus: "Biergarten", interests: ["Biergarten"], activity: "Ausgehen", group: "Afterwork & Drinks",
    lists: ["Biergärten", "Kneipen"], kinds: ["beer_garden", "pub"], slots: [{ days: [4], at: "18:30" }, { days: [6], at: "15:00" }], spots: 8,
    notes: ["Eine Maß, je größer die Runde, desto besser.", "Brotzeit und Bier, komm einfach vorbei."] },
  { key: "aylin", from: "aylin.kaffee", name: "Aylin", focus: "Töpfern & Workshops", interests: ["Töpfern & Workshops"], activity: "Sonstiges", group: "Neu in der Stadt",
    kinds: ["cultural_center", "art_gallery"], slots: [{ days: [2], at: "19:00" }, { days: [0], at: "14:00" }], spots: 4,
    notes: ["Kreativ werden, Vorkenntnisse braucht niemand.", "Workshop-Abend. Wer probiert mit?"] },
  { key: "david", from: "david.neu", name: "David", focus: "Neu in München", interests: ["Wein & Drinks", "Essen gehen"], activity: "Ausgehen", group: "Neu in der Stadt",
    lists: ["Erstes Wochenende", "Allein hingehen", "Leute kennenlernen"], kinds: ["bar", "pub"], slots: [{ days: [3], at: "19:00" }, { days: [6], at: "17:00" }], spots: 8,
    notes: ["Neu in München? Einfach dazusetzen.", "Niemand kennt sich, alle sind willkommen."] },
];

export const DM_REPLY = "Hallo! Hier schreibt die dale-Redaktion. Dieses Profil lädt zu Aktivitäten ein, beantwortet aber keine Privatnachrichten. Fragen oder Ideen gern an hallo@daleapp.de.";
export const bio = (m: Member) => `dale-Redaktion · ${m.focus}. Wir laden zu Aktivitäten in München ein.`;
export const displayName = (m: Member) => `${m.name} von dale`;
export const username = (m: Member) => `dale.${m.key}`;
export const byKey = (k: string) => ROSTER.find((m) => m.key === k);

// ---------- Zeit (Europe/Berlin) ----------
function berlinParts(d: Date) {
  const p = Object.fromEntries(new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Berlin", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hour12: false, weekday: "short",
  }).formatToParts(d).map((x) => [x.type, x.value]));
  const wd = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].indexOf(p.weekday);
  return { y: +p.year, m: +p.month, d: +p.day, hour: +p.hour % 24, wd };
}
function berlinToUtc(y: number, m: number, d: number, hh: number, mm: number) {
  const guess = new Date(Date.UTC(y, m - 1, d, hh, mm));
  const s = new Intl.DateTimeFormat("en-US", { timeZone: "Europe/Berlin", timeZoneName: "shortOffset" }).formatToParts(guess)
    .find((x) => x.type === "timeZoneName")?.value ?? "GMT+1";
  const off = Number(s.match(/GMT([+-]\d+)/)?.[1] ?? 1);
  return new Date(guess.getTime() - off * 3600e3);
}
export const berlinHour = () => berlinParts(new Date()).hour;

/** Nächster passender Termin 1 bis 7 Tage voraus (nie heute, damit sich Leute einplanen können). */
export function nextSlot(m: Member, now = new Date(), taken: number[] = []): Date | null {
  const opts: Date[] = [];
  for (let i = 1; i <= 7; i++) {
    const day = berlinParts(new Date(now.getTime() + i * 86400e3));
    for (const s of m.slots) {
      if (!s.days.includes(day.wd)) continue;
      const [hh, mm] = s.at.split(":").map(Number);
      const t = berlinToUtc(day.y, day.m, day.d, hh, mm);
      if (!taken.some((x) => Math.abs(x - t.getTime()) < 20 * 3600e3)) opts.push(t);
    }
  }
  return opts.length ? opts[Math.floor(Math.random() * Math.min(3, opts.length))] : null;
}

// ---------- Orte nur aus unserer Datenbank (keine Google-Kosten) ----------
type Spot = { id: string; name: string | null; lat: number; lng: number };
const pick = <T>(a: T[]) => a[Math.floor(Math.random() * a.length)];

export async function pickSpot(db: SupabaseClient, m: Member, daleId: string): Promise<Spot | null> {
  const ok = (s: any) => s && s.name && !s.hidden && (!m.nameLike || m.nameLike.some((w) => s.name.toLowerCase().includes(w)));
  if (m.lists?.length) {
    const { data: ls } = await db.from("lists").select("id,title").eq("owner_id", daleId);
    const ids = (ls ?? []).filter((l: any) => m.lists!.some((t) => l.title.toLowerCase().includes(t.toLowerCase()))).map((l: any) => l.id);
    if (ids.length) {
      const { data } = await db.from("list_spots").select("spot:spots(id,name,lat,lng,hidden)").in("list_id", ids).limit(200);
      const pool = (data ?? []).map((r: any) => r.spot).filter(ok);
      if (pool.length) return pick(pool);
    }
  }
  if (m.kinds?.length) {
    let q = db.from("spots").select("id,name,lat,lng,hidden").in("kind", m.kinds).eq("hidden", false).not("name", "is", null);
    if (m.nameLike?.length) q = q.or(m.nameLike.map((w) => `name.ilike.%${w}%`).join(","));
    const { data } = await q.order("fame", { ascending: false, nullsFirst: false }).limit(40);
    const pool = (data ?? []).filter(ok);
    if (pool.length) return pick(pool);
  }
  return null;
}

// ---------- Zustand ----------
export type TeamRow = { user_id: string; key: string; active: boolean; per_week: number; last_auto_at: string | null };

export async function teamRows(db: SupabaseClient): Promise<TeamRow[]> {
  const { data, error } = await db.from("team_members").select("user_id,key,active,per_week,last_auto_at");
  if (error) throw new Error(`team_members: ${error.message}`);
  return (data ?? []) as TeamRow[];
}
export async function teamPaused(db: SupabaseClient) {
  const { data } = await db.from("team_settings").select("paused").eq("id", 1).maybeSingle();
  return !!data?.paused;
}
async function daleUserId(db: SupabaseClient) {
  const { data } = await db.from("profiles").select("id").eq("username", "dale").maybeSingle();
  return data?.id as string | undefined;
}
async function groupIdByName(db: SupabaseClient, daleId: string, name?: string) {
  if (!name) return null;
  const { data } = await db.from("groups").select("id").eq("owner_id", daleId).eq("name", name).maybeSingle();
  return (data?.id as string) ?? null;
}

const when = (d: Date) => new Intl.DateTimeFormat("de-DE", { timeZone: "Europe/Berlin", weekday: "long", hour: "2-digit", minute: "2-digit" }).format(d);

/** Eine Aktivität für eine Team-Person anlegen. Ohne Angaben: Ort, Zeit und Text automatisch. */
export async function createActivity(db: SupabaseClient, row: TeamRow, o: {
  spot_id?: string; starts_at?: string; note?: string; activity?: string; spots_needed?: number | null; announce?: boolean;
} = {}) {
  const m = byKey(row.key);
  if (!m) throw new Error(`Unbekannte Team-Person ${row.key}`);
  const daleId = await daleUserId(db);
  if (!daleId) throw new Error("Konto dale fehlt");
  let spot: Spot | null = null;
  if (o.spot_id) {
    const { data } = await db.from("spots").select("id,name,lat,lng").eq("id", o.spot_id).maybeSingle();
    spot = data as any;
  } else spot = await pickSpot(db, m, daleId);
  if (!spot) throw new Error(`Kein passender Ort für ${m.focus}`);
  let start = o.starts_at ? new Date(o.starts_at) : null;
  if (!start) {
    const { data: mine } = await db.from("meetups").select("starts_at").eq("host_id", row.user_id).gte("starts_at", new Date().toISOString());
    start = nextSlot(m, new Date(), (mine ?? []).map((x: any) => Date.parse(x.starts_at)));
  }
  if (!start) throw new Error("Kein freier Termin in den nächsten 7 Tagen");
  const note = (o.note?.trim() || pick(m.notes)).replaceAll("{ort}", spot.name ?? "dem Treffpunkt").slice(0, 280);
  const group_id = await groupIdByName(db, daleId, m.group);
  const { data: mu, error } = await db.from("meetups").insert({
    host_id: row.user_id, spot_id: spot.id, starts_at: start.toISOString(), note,
    activity: o.activity ?? m.activity, group_id, spots_needed: o.spots_needed === undefined ? (m.spots ?? null) : o.spots_needed,
  }).select("id,starts_at,note").single();
  if (error) throw new Error(`Aktivität: ${error.message}`);
  if (group_id) await db.from("group_members").upsert({ group_id, user_id: row.user_id }, { onConflict: "group_id,user_id", ignoreDuplicates: true });
  if (group_id && o.announce !== false) {
    await db.from("group_messages").insert({ group_id, user_id: row.user_id,
      body: `Neue Aktivität: ${note} ${when(start)}, ${spot.name}. Zusagen geht direkt in der Aktivität.` });
  }
  await db.from("team_members").update({ last_auto_at: new Date().toISOString() }).eq("user_id", row.user_id);
  return { meetup: mu, spot: spot.name, group_id };
}

/** Feste ehrliche Antwort auf Privatnachrichten an Team-Profile (höchstens einmal pro Person und Woche). */
export async function answerDms(db: SupabaseClient, team: string[]) {
  if (!team.length) return 0;
  const since = new Date(Date.now() - 2 * 86400e3).toISOString();
  const { data: inc } = await db.from("direct_messages").select("sender_id,recipient_id,created_at")
    .in("recipient_id", team).gte("created_at", since).order("created_at", { ascending: false }).limit(200);
  const set = new Set(team);
  const pairs = new Map<string, any>();
  for (const m of inc ?? []) if (!set.has(m.sender_id)) pairs.set(`${m.recipient_id}|${m.sender_id}`, m);
  let n = 0;
  const week = new Date(Date.now() - 7 * 86400e3).toISOString();
  for (const [k] of pairs) {
    const [t, human] = k.split("|");
    const { count } = await db.from("direct_messages").select("id", { count: "exact", head: true })
      .eq("sender_id", t).eq("recipient_id", human).eq("body", DM_REPLY).gte("created_at", week);
    if ((count ?? 0) > 0) continue; // diese Woche schon geantwortet
    await db.from("direct_messages").insert({ sender_id: t, recipient_id: human, body: DM_REPLY });
    n++;
  }
  return n;
}

/** Cron: jede aktive Person bekommt ihren Takt (Aktivitäten pro Woche), höchstens 3 neue pro Lauf. */
export async function tick(db: SupabaseClient) {
  const rows = await teamRows(db);
  const out: any = { dms: await answerDms(db, rows.map((r) => r.user_id)), made: [] as string[], why: [] as string[] };
  if (await teamPaused(db)) return { ...out, paused: true };
  const h = berlinHour();
  if (h < 8 || h >= 21) return { ...out, skipped: "nur 8 bis 21 Uhr" };
  const week = new Date(Date.now() - 7 * 86400e3).toISOString();
  const due: TeamRow[] = [];
  for (const r of rows.filter((x) => x.active && x.per_week > 0)) {
    const { count } = await db.from("meetups").select("id", { count: "exact", head: true }).eq("host_id", r.user_id).gte("created_at", week);
    const gapH = (7 * 24) / r.per_week * 0.8;
    const last = r.last_auto_at ? (Date.now() - Date.parse(r.last_auto_at)) / 3600e3 : 1e9;
    if ((count ?? 0) < r.per_week && last >= Math.min(gapH, 24)) due.push(r);
  }
  for (const r of due.sort(() => Math.random() - 0.5).slice(0, 3)) {
    try { const x = await createActivity(db, r); out.made.push(`${r.key}: ${x.spot}`); }
    catch (e) { out.why.push(`${r.key}: ${e instanceof Error ? e.message : e}`); }
  }
  return out;
}
