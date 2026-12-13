// Demo-Leben: Bots verhalten sich wie echte Menschen in München.
// - Persönlichkeit (einmalig, Claude): Wohnviertel, Arbeit, Alter, Rhythmus, Gewohnheiten, Lieblingsorte.
// - Tagesplan (einmal täglich ab 5 Uhr, Claude, in Gruppen zu 8 Bots): echte Orte mit Uhrzeiten,
//   passend zu Wochentag und Wetter, dazu ab und zu ein Gesuch, eine Liste oder eine neue Community.
// - Bewegung (alle 10 Min, regelbasiert, ohne Claude): Check-in/Check-out nach Plan,
//   "Ich komm vorbei", Momente vor Ort, Gesuche posten, bei passenden Gesuchen zusagen, Reaktionen.
// Alles hängt an profiles.is_demo und verschwindet mit action "clear".
import { VOICE } from "./style.ts";
import { category } from "./cats.ts";
import Anthropic from "npm:@anthropic-ai/sdk";

type Spot = { id: string; lat: number; lng: number; category: string };
export type Deps = {
  db: any;
  resolvePlace: (name: string) => Promise<Spot | null>;
  postMoment: (uid: string, place: { name: string; spot: Spot }, caption: string) => Promise<string | null>;
  createBot: (b: { username: string; name: string; bio: string; interests: string[] }) => Promise<string | null>;
};

// ---------- München ----------
export const AREAS: Record<string, [number, number]> = {
  "Schwabing": [48.1615, 11.5850], "Maxvorstadt": [48.1505, 11.5690], "Glockenbachviertel": [48.1300, 11.5705],
  "Haidhausen": [48.1290, 11.5960], "Au": [48.1235, 11.5850], "Untergiesing": [48.1130, 11.5770],
  "Obergiesing": [48.1105, 11.5930], "Sendling": [48.1180, 11.5460], "Westend": [48.1355, 11.5400],
  "Neuhausen": [48.1550, 11.5340], "Bogenhausen": [48.1460, 11.6100], "Lehel": [48.1390, 11.5880],
  "Altstadt": [48.1372, 11.5755], "Ludwigsvorstadt": [48.1330, 11.5560], "Milbertshofen": [48.1850, 11.5700],
  "Pasing": [48.1500, 11.4620], "Berg am Laim": [48.1240, 11.6300], "Thalkirchen": [48.1030, 11.5480],
  "Nymphenburg": [48.1580, 11.5100], "Laim": [48.1380, 11.5030],
};
const WORK: Record<string, [number, number] | null> = {
  "Innenstadt": [48.1390, 11.5700], "Werksviertel": [48.1230, 11.6040], "Parkstadt Schwabing": [48.1830, 11.5900],
  "Arnulfpark": [48.1430, 11.5480], "Uni (LMU/TU)": [48.1500, 11.5800], "Garching Forschungszentrum": [48.2650, 11.6710],
  "Klinikum Großhadern": [48.1100, 11.4690], "Messestadt": [48.1350, 11.6950], "Homeoffice": null,
  "Schichtdienst Gastro": [48.1350, 11.5750], "Selbstständig, wechselnd": null,
};
const CATS = ["cafe", "food", "bar", "nightlife", "outdoor", "culture", "sport", "other"];
const ACTIVITIES = ["Tennis", "Padel", "Laufen", "Fitness", "Bouldern", "Fußball", "Tanzen", "Yoga", "Brettspiele", "Ausgehen", "Kaffee", "Sonstiges"];
// Feste Interessen-Liste der App ("Ihr habt N Gemeinsamkeiten")
const INTERESTS = ["Kaffee", "Brunch", "Natur", "Drinks", "Essen gehen", "Kultur", "Sport", "Neue Leute", "Musik", "Flohmarkt", "Laufen", "Rooftops", "Tennis", "Fitness", "Yoga", "Tanzen", "Bouldern", "Brettspiele", "Fotografie", "Konzerte"];
// Welche Interessen zu welcher Gesuch-Aktivität passen
const FITS: Record<string, string[]> = { Padel: ["Tennis", "Sport"], "Fußball": ["Sport"], Ausgehen: ["Drinks", "Neue Leute", "Musik"], Sonstiges: ["Neue Leute"], Tanzen: ["Tanzen", "Musik"] };
const PLAN_BATCH = 8;
const NEW_PLACES_PER_BATCH = 30; // Google-Kosten deckeln

const pick = <T>(a: T[]) => a[Math.floor(Math.random() * a.length)];
const shuffle = <T>(a: T[]) => [...a].sort(() => Math.random() - 0.5);
function hash(s: string) { let h = 2166136261; for (const c of s) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return (h >>> 0) / 4294967295; }
const near = (lat: number, lng: number, km: number) => [lat + (Math.random() - 0.5) * km / 55, lng + (Math.random() - 0.5) * km / 37] as const;

// ---------- Zeit (Europe/Berlin) ----------
function berlin(d = new Date()) {
  const p = Object.fromEntries(new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Berlin", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hour12: false, weekday: "long",
  }).formatToParts(d).map((x) => [x.type, x.value]));
  return { date: `${p.year}-${p.month}-${p.day}`, hour: Number(p.hour) % 24, minute: Number(p.minute), weekday: p.weekday };
}
function offsetMin(d: Date) {
  const s = new Intl.DateTimeFormat("en-US", { timeZone: "Europe/Berlin", timeZoneName: "shortOffset" }).formatToParts(d)
    .find((x) => x.type === "timeZoneName")?.value ?? "GMT+1";
  const m = s.match(/GMT([+-]\d+)(?::(\d+))?/);
  return m ? Number(m[1]) * 60 + Math.sign(Number(m[1])) * Number(m[2] ?? 0) : 60;
}
/** Plan-Tag: Kalendertag in Berlin, aber erst ab 5 Uhr (die Nacht gehört zum Vortag). */
export function planDay(now = new Date()) { return berlin(new Date(now.getTime() - 5 * 3600e3)).date; }
/** "HH:MM" am Plan-Tag als echte Zeit; Uhrzeiten vor 5 Uhr liegen am Folgetag. */
function at(day: string, hm: string): Date {
  const [h, m] = hm.split(":").map(Number);
  const base = Date.parse(`${day}T00:00:00Z`) + ((h < 5 ? h + 24 : h) * 60 + (m || 0)) * 60e3;
  return new Date(base - offsetMin(new Date(base)) * 60e3);
}

// ---------- Claude ----------
async function claudeJson(system: string, prompt: string, schema: any, maxTokens = 16000): Promise<any | null> {
  if (!Deno.env.get("ANTHROPIC_API_KEY")) return null;
  try {
    const res = await new Anthropic().messages.create({
      model: "claude-opus-5-5", max_tokens: maxTokens, system,
      output_config: { effort: "low", format: { type: "json_schema", schema } },
      messages: [{ role: "user", content: prompt }],
    } as any);
    if (res.stop_reason === "refusal" || res.stop_reason === "max_tokens") { console.error("claude stop", res.stop_reason); return null; }
    const t = res.content.find((b: any) => b.type === "text") as any;
    return JSON.parse(t?.text ?? "null");
  } catch (e) { console.error("claude", e); return null; }
}
const SYSTEM = "Du simulierst glaubwürdige Münchner Testnutzer für eine Social-App (dale: was gerade um dich los ist, Spots, Gesuche, Communities). " +
  "Die Nutzer sind klar als Demo markiert. Denk wie echte Menschen: Arbeit, Wege, Müdigkeit, Wetter, Wochentag, Jahreszeit, Geld. " +
  "Nutze nur echte, existierende Münchner Orte mit ihrem gängigen Namen. Keine echten Personen, keine Werbung, nichts Anstößiges. Alles auf Deutsch.\n\n" + VOICE;

const str = { type: "string" };
const personaSchema = {
  type: "object", additionalProperties: false, required: ["people"],
  properties: { people: { type: "array", items: {
    type: "object", additionalProperties: false,
    required: ["who", "home", "work", "job", "age", "rhythm", "routine", "favorites", "interests"],
    properties: {
      who: { type: "integer" }, home: { type: "string", enum: Object.keys(AREAS) }, work: { type: "string", enum: Object.keys(WORK) },
      job: str, age: { type: "integer" }, rhythm: { type: "string", enum: ["frueh", "normal", "nachteule"] },
      routine: str, favorites: { type: "array", items: str }, interests: { type: "array", items: { type: "string", enum: INTERESTS } },
    },
  } } },
};
const newBotSchema = {
  type: "object", additionalProperties: false, required: ["people"],
  properties: { people: { type: "array", items: {
    type: "object", additionalProperties: false, required: ["first_name", "nick", "bio"],
    properties: { first_name: str, nick: str, bio: str },
  } } },
};
const planSchema = {
  type: "object", additionalProperties: false, required: ["plans"],
  properties: { plans: { type: "array", items: {
    type: "object", additionalProperties: false, required: ["who", "stops", "gesuche", "lists", "groups"],
    properties: {
      who: { type: "integer" },
      stops: { type: "array", items: {
        type: "object", additionalProperties: false, required: ["from", "to", "place", "category", "activity", "moment", "caption"],
        properties: { from: str, to: str, place: str, category: { type: "string", enum: CATS }, activity: str, moment: { type: "boolean" }, caption: str },
      } },
      gesuche: { type: "array", items: {
        type: "object", additionalProperties: false, required: ["post_at", "activity", "note", "place", "starts_in_days", "starts_at", "group"],
        properties: { post_at: str, activity: { type: "string", enum: ACTIVITIES }, note: str, place: str, starts_in_days: { type: "integer" }, starts_at: str, group: str },
      } },
      lists: { type: "array", items: {
        type: "object", additionalProperties: false, required: ["title", "emoji", "description", "places"],
        properties: { title: str, emoji: str, description: str, places: { type: "array", items: {
          type: "object", additionalProperties: false, required: ["name", "note"], properties: { name: str, note: str },
        } } },
      } },
      groups: { type: "array", items: {
        type: "object", additionalProperties: false, required: ["name", "about", "interests"],
        properties: { name: str, about: str, interests: { type: "array", items: { type: "string", enum: INTERESTS } } },
      } },
    },
  } } },
};

async function weather(day: string): Promise<string> {
  try {
    const r = await fetch(`https://api.open-meteo.com/v1/forecast?latitude=48.137&longitude=11.575&daily=temperature_2m_max,temperature_2m_min,precipitation_sum,precipitation_probability_max,weather_code,sunset&timezone=Europe%2FBerlin&start_date=${day}&end_date=${day}`);
    const d = (await r.json()).daily;
    return `${Math.round(d.temperature_2m_min[0])} bis ${Math.round(d.temperature_2m_max[0])} °C, Regen ${d.precipitation_sum[0]} mm (Wahrscheinlichkeit ${d.precipitation_probability_max[0]} %), Wettercode ${d.weather_code[0]}, Sonnenuntergang ${String(d.sunset[0]).slice(11)}`;
  } catch { return "unbekannt"; }
}

export function makeLife({ db, resolvePlace, postMoment, createBot }: Deps) {
  async function bots(): Promise<any[]> {
    const { data } = await db.from("profiles").select("id, username, display_name, bio, interests").eq("is_demo", true);
    return data ?? [];
  }

  // ---------- Persönlichkeiten ----------
  /** Legt fehlende Bots bis `target` an und gibt allen ohne Persönlichkeit eine (max. 25 pro Aufruf). */
  async function personas(target = 0) {
    const log: string[] = [];
    let all = await bots();
    if (target > all.length) {
      const taken = new Set(all.map((b) => b.username));
      const want = Math.min(target - all.length, 60);
      const r = await claudeJson(SYSTEM, `Erfinde ${want} unterschiedliche Münchner Testnutzer zwischen 19 und 45: Vorname (vielfältig, auch nicht-deutsche Namen), kurzer Nickname in Kleinbuchstaben ohne Leerzeichen (Viertel, Hobby, Spitzname), und eine kurze, echte Profil-Bio (max. 80 Zeichen, wie Leute sie wirklich schreiben).`, newBotSchema, 8000);
      for (const p of r?.people ?? []) {
        const username = `${p.first_name}.${p.nick}`.toLowerCase().normalize("NFKD").replace(/[^a-z0-9._]/g, "").slice(0, 28);
        if (!username || taken.has(username)) continue;
        taken.add(username);
        if (await createBot({ username, name: p.first_name, bio: String(p.bio).slice(0, 120), interests: [] })) log.push(`+${username}`);
      }
      all = await bots();
    }
    const { data: have } = await db.from("demo_personas").select("user_id");
    const done = new Set((have ?? []).map((x: any) => x.user_id));
    const todo = all.filter((b) => !done.has(b.id)).slice(0, 25);
    if (!todo.length) return { bots: all.length, personas: done.size, log };
    const prompt = `Gib jedem dieser Testnutzer ein glaubwürdiges Leben in München. Verteile sie realistisch über die Viertel (Studis eher Maxvorstadt/Schwabing, Familien seltener, Leute in den 30ern Haidhausen/Glockenbach/Sendling usw.).
Passe alles zur Bio an. routine = 1-2 Sätze mit festen Gewohnheiten (z. B. "Di+Do 19 Uhr Laufen an der Isar, freitags Afterwork, sonntags Flohmarkt oder Brunch").
favorites = 5-8 echte Lieblingsorte in München (Cafés, Bars, Restaurants, Parks, Sportorte), gern in der Nähe von Wohnung/Arbeit.
interests = 3-6 passende Werte aus: ${INTERESTS.join(", ")}.
Nutzer (Index: Name, Bio):
${todo.map((b, i) => `${i}: ${b.display_name} – ${b.bio ?? ""}`).join("\n")}`;
    const r = await claudeJson(SYSTEM, prompt, personaSchema);
    const rows = [];
    for (const p of r?.people ?? []) {
      const b = todo[p.who];
      if (!b || !AREAS[p.home]) continue;
      const [hl, hg] = near(...AREAS[p.home], 1.2);
      const w = WORK[p.work];
      rows.push({
        user_id: b.id, home: p.home, home_lat: hl, home_lng: hg, work: p.work,
        work_lat: w ? w[0] : null, work_lng: w ? w[1] : null, job: String(p.job).slice(0, 80), age: p.age,
        rhythm: p.rhythm, routine: String(p.routine).slice(0, 300), favorites: (p.favorites ?? []).slice(0, 8), interests: [...new Set(p.interests ?? [])].slice(0, 6),
      });
      await db.from("profiles").update({ interests: [...new Set(p.interests ?? [])].slice(0, 6) }).eq("id", b.id);
    }
    if (rows.length) await db.from("demo_personas").upsert(rows);
    return { bots: all.length, personas: done.size + rows.length, log };
  }

  // ---------- Tagespläne ----------
  /** Spot für einen Ortsnamen; unbekannte Orte nur begrenzt über Google, sonst ein passender Spot in der Nähe. */
  async function spotFor(name: string, cat: string, lat: number, lng: number, budget: { n: number }): Promise<Spot | null> {
    if (name) {
      const { data: cached } = await db.from("demo_places").select("spot:spots(id, lat, lng, category)").eq("name", name).maybeSingle();
      if (cached?.spot) return cached.spot;
      if (budget.n > 0) { budget.n--; const s = await resolvePlace(name); if (s) return s; }
    }
    const c = cat === "sport" ? "outdoor" : cat;
    const { data } = await db.from("spots").select("id, lat, lng, category").eq("category", c)
      .gte("lat", lat - 0.02).lte("lat", lat + 0.02).gte("lng", lng - 0.03).lte("lng", lng + 0.03).limit(40);
    return data?.length ? pick(data) : null;
  }

  async function planBatch(day: string, batch: any[], log: string[]) {
    const ids = batch.map((b) => b.user_id);
    const { data: recent } = await db.from("demo_days").select("user_id, day, plan").in("user_id", ids).lt("day", day).gte("day", new Date(Date.parse(day) - 3 * 86400e3).toISOString().slice(0, 10));
    const hist = (uid: string) => (recent ?? []).filter((r: any) => r.user_id === uid)
      .map((r: any) => `${r.day}: ${(r.plan.stops ?? []).map((s: any) => s.place).join(", ") || "zu Hause"}`).join(" | ");
    const { data: groups } = await db.from("groups").select("name").eq("is_public", true).limit(40);
    const { data: openG } = await db.from("meetups").select("activity, note").gt("expires_at", new Date().toISOString()).limit(15);
    const { data: known } = await db.from("demo_places").select("name").limit(300);
    const { data: recentM } = await db.from("moments").select("caption, author:profiles!moments_author_id_fkey!inner(is_demo)").eq("author.is_demo", true)
      .order("created_at", { ascending: false }).limit(40);
    const recentTexts = (recentM ?? []).map((m: any) => m.caption).filter(Boolean).join(" | ");
    const b = berlin(at(day, "12:00"));
    const prompt = `Heute ist ${b.weekday}, ${day} in München. Wetter: ${await weather(day)}.
Schreib für jeden Nutzer einen realistischen Tagesablauf von 5 Uhr bis 5 Uhr nachts.

Regeln:
- stops = nur Aufenthalte an öffentlichen Orten (Café, Bar, Park, Restaurant, Sport, Kultur, Markt). Zuhause, Arbeit und Wege NICHT eintragen.
- Uhrzeiten "HH:MM", 24 h. Zeiten nach Mitternacht als "00:30" usw. (bis 04:59). Stops dürfen sich nicht überschneiden, zwischen zwei Orten Wegzeit lassen.
- Realistisch nach Persönlichkeit, Wochentag, Wetter und Jahreszeit: unter der Woche arbeiten die meisten tagsüber, mittags mal Essen in Arbeitsnähe, abends 0-2 Orte. Am Wochenende länger schlafen, Brunch, Märkte, Isar/Parks bei gutem Wetter, abends Bars/Clubs. Bei Regen/Kälte drinnen. Nicht jeder geht jeden Tag raus (ca. 20 % bleiben zu Hause = keine stops).
- Gewohnheiten (routine) einhalten, Lieblingsorte oft nutzen, aber nicht jeden Tag dasselbe wie in den letzten Tagen.
- Nutzer in derselben Liste dürfen sich verabreden (gleicher Ort, gleiche Zeit, beide eintragen).
- place = echter Ortsname (bekannte Orte bevorzugt: ${(known ?? []).map((k: any) => k.name).slice(0, 120).join(", ")}). Kein Ort außerhalb Münchens außer bei Ausflügen.
- activity = kurz, was die Person dort macht ("Flat White und Laptop", "Feierabendbier mit Kollegen").
- moment = true nur, wenn die Person dort wirklich ein Foto posten würde (ca. jeder 4. Stop). caption = kurze, echte Bildunterschrift im Ton oben (max. 80 Zeichen, mit einem konkreten Detail zu genau diesem Ort und Moment), sonst "".
- gesuche: nur ca. jeder 6. Nutzer, höchstens 1. Wie ein echter Mensch, der Leute sucht ("Suche Tennispartner für Samstag, eher Anfänger 🎾", "Wer kommt heute mit zum Pubquiz?"). post_at = wann gepostet. starts_in_days = 0 für heute, 1 für morgen usw. (max. 6), starts_at = Treffzeit "HH:MM" auf volle oder halbe Stunde (z. B. "08:00", "19:30"); wenn der Text eine Zeit nennt ("morgen früh", "ab 15 Uhr"), MUSS starts_at dazu passen; "" nur wenn wirklich offen (z. B. "irgendwann unter der Woche"). place = konkreter echter Ort (Tennisplatz, Boulderhalle, Bar, Park, Laufstrecke-Startpunkt) in etwa 3 von 4 Gesuchen, sonst "". group = Name einer bestehenden Community oder "". note max. 120 Zeichen, passt zu Zeit und Ort.
- lists: nur ca. jeder 20. Nutzer, höchstens 1, aus echten eigenen Lieblingsorten (4-7 Orte, je kurze persönliche Notiz).
- groups: sehr selten (höchstens 1 im ganzen Block), nur wenn eine passende Community fehlt. Bestehende: ${(groups ?? []).map((g: any) => g.name).join(", ")}.
Diese Texte gab es schon, NICHT wiederholen oder nachahmen: ${recentTexts || "–"}
Offene Gesuche anderer gerade: ${(openG ?? []).map((g: any) => `${g.activity ?? ""} ${g.note ?? ""}`.trim()).join(" / ") || "keine"}.

Nutzer:
${batch.map((p, i) => `${i}: ${p.name}, ${p.age}, ${p.job}, wohnt ${p.home}, arbeitet ${p.work}, Rhythmus ${p.rhythm}. Gewohnheiten: ${p.routine}. Lieblingsorte: ${(p.favorites ?? []).join(", ")}. Interessen: ${(p.interests ?? []).join(", ")}. Letzte Tage: ${hist(p.user_id) || "–"}`).join("\n")}`;
    const r = await claudeJson(SYSTEM, prompt, planSchema);
    if (!r) { log.push("Plan: Claude-Fehler"); return 0; }
    const budget = { n: NEW_PLACES_PER_BATCH };
    let n = 0;
    for (const p of r.plans ?? []) {
      const per = batch[p.who];
      if (!per) continue;
      const stops = [];
      for (const s of (p.stops ?? []).slice(0, 6)) {
        if (!/^\d\d?:\d\d$/.test(s.from) || !/^\d\d?:\d\d$/.test(s.to)) continue;
        const from = at(day, s.from), to0 = at(day, s.to);
        const to = to0 > from ? to0 : new Date(from.getTime() + 90 * 60e3);
        const anchor: [number, number] = per.work_lat && from.getUTCHours() < 16 && !/Sat|Sun/.test(b.weekday) ? [per.work_lat, per.work_lng] : [per.home_lat, per.home_lng];
        const spot = await spotFor(String(s.place ?? ""), s.category, anchor[0], anchor[1], budget);
        if (!spot) continue;
        stops.push({ from: from.toISOString(), to: to.toISOString(), place: s.place, spot_id: spot.id, lat: spot.lat, lng: spot.lng,
          category: spot.category, activity: String(s.activity ?? "").slice(0, 80), moment: !!s.moment, caption: String(s.caption ?? "").slice(0, 120) });
      }
      const gesuche = [];
      for (const g of (p.gesuche ?? []).slice(0, 1)) {
        const spot = g.place ? await spotFor(g.place, ["Tennis", "Padel", "Laufen", "Fußball", "Yoga"].includes(g.activity) ? "outdoor" : g.activity === "Kaffee" ? "cafe" : "bar", per.home_lat, per.home_lng, budget) : null;
        // Treffzeit auf 15 Minuten runden, Tag-Versatz (morgen, übermorgen) beachten
        let starts: string | null = null;
        if (/^\d\d?:\d\d$/.test(g.starts_at)) {
          const [hh, mm] = g.starts_at.split(":").map(Number);
          const rounded = `${String(hh).padStart(2, "0")}:${String(Math.round(mm / 15) * 15 % 60).padStart(2, "0")}`;
          const plus = Math.max(0, Math.min(6, Number(g.starts_in_days) || 0));
          const d0 = new Date(Date.parse(`${day}T12:00:00Z`) + plus * 86400e3).toISOString().slice(0, 10);
          starts = at(d0, rounded).toISOString();
        }
        gesuche.push({ post_at: at(day, /^\d\d?:\d\d$/.test(g.post_at) ? g.post_at : "18:00").toISOString(), activity: g.activity,
          note: String(g.note).slice(0, 140), spot_id: spot?.id ?? null, starts_at: starts, group: g.group || null });
      }
      await db.from("demo_days").upsert({ user_id: per.user_id, day, plan: { stops, gesuche, lists: (p.lists ?? []).slice(0, 1), groups: (p.groups ?? []).slice(0, 1) } });
      n++;
    }
    // Wer im Block nichts bekam, bleibt heute zu Hause (sonst wird er jede Runde neu geplant).
    for (const per of batch) await db.from("demo_days").upsert({ user_id: per.user_id, day, plan: { stops: [], gesuche: [], lists: [], groups: [] } }, { ignoreDuplicates: true });
    log.push(`Pläne: ${n}, neue Orte über Google: ${NEW_PLACES_PER_BATCH - budget.n}`);
    return n;
  }

  // ---------- Bewegung ----------
  async function checkIn(uid: string, spotId: string) {
    const now = new Date().toISOString();
    await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", uid).neq("spot_id", spotId).not("checked_in_at", "is", null);
    await db.from("spot_visits").upsert({ user_id: uid, spot_id: spotId, last_visit_at: now, checked_in_at: now, recommended: Math.random() < 0.8 }, { onConflict: "user_id,spot_id" });
    await db.from("demo_state").upsert({ user_id: uid, spot_id: spotId, since: now });
  }
  async function checkOut(uid: string, spotId: string | null) {
    if (spotId) await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", uid).eq("spot_id", spotId);
    await db.from("demo_state").upsert({ user_id: uid, spot_id: null, since: new Date().toISOString() });
  }

  async function life(opts: { plan?: boolean } = {}) {
    const log: string[] = [];
    const now = new Date();
    const day = planDay(now);
    const { data: pers } = await db.from("demo_personas").select("*, profile:profiles(display_name, is_demo)");
    const people = (pers ?? []).filter((p: any) => p.profile?.is_demo).map((p: any) => ({ ...p, name: p.profile.display_name }));
    if (!people.length) return { error: "erst action personas ausführen" };
    const { data: days } = await db.from("demo_days").select("user_id, plan, flags").eq("day", day);
    const plans = new Map<string, any>((days ?? []).map((d: any) => [d.user_id, d]));

    // 1) Fehlende Tagespläne: ein Block pro Lauf
    const missing = people.filter((p: any) => !plans.has(p.user_id));
    if (missing.length && opts.plan !== false) {
      await planBatch(day, shuffle(missing).slice(0, PLAN_BATCH), log);
      const { data: again } = await db.from("demo_days").select("user_id, plan, flags").eq("day", day);
      for (const d of again ?? []) plans.set(d.user_id, d);
    }

    const { data: states } = await db.from("demo_state").select("user_id, spot_id");
    const where = new Map<string, string | null>((states ?? []).map((s: any) => [s.user_id, s.spot_id]));
    let moved = 0, posted = 0, announced = 0, gesuche = 0;
    const t = now.getTime();
    for (const p of people) {
      const d = plans.get(p.user_id);
      const flags = { ...(d?.flags ?? {}) };
      const stops = d?.plan?.stops ?? [];
      // Jeder kommt ein paar Minuten früher oder später (fest pro Bot und Stop)
      const j = (i: number, k: string) => (hash(`${p.user_id}${day}${i}${k}`) - 0.5) * 20 * 60e3;
      const idx = stops.findIndex((s: any, i: number) => Date.parse(s.from) + j(i, "a") <= t && t < Date.parse(s.to) + j(i, "b"));
      const cur = idx >= 0 ? stops[idx] : null;
      const was = where.get(p.user_id) ?? null;
      if ((cur?.spot_id ?? null) !== was) {
        if (was) await checkOut(p.user_id, was);
        if (cur) await checkIn(p.user_id, cur.spot_id);
        moved++;
      } else if (cur) {
        // Check-in frisch halten (App zählt "gerade da" 2 Stunden)
        const { data: v } = await db.from("spot_visits").select("checked_in_at").eq("user_id", p.user_id).eq("spot_id", cur.spot_id).maybeSingle();
        if (!v?.checked_in_at || t - Date.parse(v.checked_in_at) > 90 * 60e3) await checkIn(p.user_id, cur.spot_id);
      }
      // Moment vor Ort, 10-40 Min nach Ankunft
      if (cur && cur.moment && !flags[`m${idx}`] && posted < 4 && t > Date.parse(cur.from) + (10 + hash(p.user_id + idx) * 30) * 60e3) {
        flags[`m${idx}`] = 1;
        const id = await postMoment(p.user_id, { name: cur.place, spot: { id: cur.spot_id, lat: cur.lat, lng: cur.lng, category: cur.category } }, cur.caption || cur.activity);
        if (id) posted++;
      }
      // "Ich komm vorbei": manchmal 15-45 Min vorher
      for (const [i, s] of stops.entries()) {
        const lead = Date.parse(s.from) - t;
        if (flags[`p${i}`] || lead < 15 * 60e3 || lead > 45 * 60e3) continue;
        flags[`p${i}`] = 1;
        if (hash(p.user_id + s.from) < 0.4) {
          announced++;
          await db.from("spot_plans").upsert({ user_id: p.user_id, spot_id: s.spot_id, arrive_at: s.from }, { onConflict: "user_id,spot_id" });
        }
      }
      // Gesuch posten
      for (const [i, g] of (d?.plan?.gesuche ?? []).entries()) {
        if (flags[`g${i}`] || Date.parse(g.post_at) > t) continue;
        flags[`g${i}`] = 1;
        let groupId = null;
        if (g.group) { const { data: gr } = await db.from("groups").select("id").eq("name", g.group).maybeSingle(); groupId = gr?.id ?? null; }
        const startsAt = g.starts_at && Date.parse(g.starts_at) > t ? g.starts_at : null;
        const row: any = { host_id: p.user_id, note: g.note, activity: g.activity, starts_at: startsAt, spot_id: g.spot_id, group_id: groupId };
        if (!g.spot_id && !groupId) { row.area_lat = Math.round(p.home_lat * 100) / 100; row.area_lng = Math.round(p.home_lng * 100) / 100; }
        const { error } = await db.from("meetups").insert(row);
        if (error) log.push(`Gesuch: ${error.message}`); else gesuche++;
      }
      // Liste anlegen (abends) und Community gründen
      for (const [i, l] of (d?.plan?.lists ?? []).entries()) {
        if (flags[`l${i}`] || berlin(now).hour < 19) continue;
        flags[`l${i}`] = 1;
        await makeList(p.user_id, l, people, log);
      }
      for (const [i, g] of (d?.plan?.groups ?? []).entries()) {
        if (flags[`c${i}`] || berlin(now).hour < 12) continue;
        flags[`c${i}`] = 1;
        await makeGroup(p.user_id, g, people, log);
      }
      if (d && JSON.stringify(flags) !== JSON.stringify(d.flags ?? {})) await db.from("demo_days").update({ flags }).eq("user_id", p.user_id).eq("day", day);
    }
    const joined = await joinGesuche(people, plans, day);
    const reacted = await react(people, where);
    // Alte "Ich komm vorbei" aufräumen
    await db.from("spot_plans").delete().lt("arrive_at", new Date(t - 3 * 3600e3).toISOString());
    const nearby = await nearYou(people, where, log).catch((e) => { log.push(`nearYou: ${e}`); return 0; });
    const crowded = await crowd(people, where, log).catch((e) => { log.push(`crowd: ${e}`); return 0; });
    const out = { day, here: [...where.values()].filter(Boolean).length, moved, posted, nearby, crowded, announced, gesuche, joined, reacted, log };
    return out;
  }

  /**
   * "Die App lebt" (Belal 13.12.): wo echte Tester gerade die App offen haben
   * (push_devices, Lage ~1 km, letzte 3 Std.), sorgen freie Bots für ein paar
   * frische Momente an guten Orten in der Nähe. Höchstens ein Moment pro
   * Tester und Lauf (alle 10 Min.), bis etwa 6 aktive Bot-Momente im Umkreis
   * von ~2 km da sind. Nachts (23–8 Uhr) nicht.
   */
  async function nearYou(people: any[], where: Map<string, string | null>, log: string[]) {
    const h = berlin().hour;
    if (h < 8 || h >= 23) return 0;
    const since = new Date(Date.now() - 3 * 3600e3).toISOString();
    const { data: devs } = await db.from("push_devices").select("user_id, last_lat, last_lng, profile:profiles(is_demo)")
      .gt("seen_at", since).not("last_lat", "is", null);
    const spots = new Map<string, [number, number]>();
    for (const d of devs ?? []) {
      if (d.profile?.is_demo) continue;
      spots.set(`${Math.round(d.last_lat * 50)}:${Math.round(d.last_lng * 50)}`, [d.last_lat, d.last_lng]);
    }
    const ids = people.map((p) => p.user_id);
    const cats = h < 11 ? ["cafe", "outdoor"] : h < 14 ? ["cafe", "food", "outdoor"] : h < 18 ? ["cafe", "outdoor", "culture", "sport", "bar"] : ["bar", "food", "nightlife"];
    let n = 0;
    for (const [lat, lng] of [...spots.values()].slice(0, 5)) {
      const box = (km: number) => ({ la: km / 111, lo: km / 74 });
      const b2 = box(2);
      const { count } = await db.from("moments").select("id", { count: "exact", head: true })
        .in("author_id", ids).gt("expires_at", new Date().toISOString())
        .gte("posted_lat", lat - b2.la).lte("posted_lat", lat + b2.la).gte("posted_lng", lng - b2.lo).lte("posted_lng", lng + b2.lo);
      if ((count ?? 0) >= 6) continue;
      const b = box(1.5);
      const load = async () => {
        const { data } = await db.from("demo_places").select("name, spot:spots(id, lat, lng, category, hidden)");
        return (data ?? []).filter((x: any) => x.spot && !x.spot.hidden && cats.includes(x.spot.category) &&
          Math.abs(x.spot.lat - lat) < b.la && Math.abs(x.spot.lng - lng) < b.lo);
      };
      let places = await load();
      if (places.length < 6) { await discover(lat, lng, cats, log); places = await load(); }
      // Nicht zweimal in 3 Std. am selben Ort
      const { data: recent } = await db.from("moments").select("spot_id").in("author_id", ids).gt("created_at", new Date(Date.now() - 3 * 3600e3).toISOString());
      const busy = new Set((recent ?? []).map((r: any) => r.spot_id));
      const free = places.filter((x: any) => !busy.has(x.spot.id));
      if (!free.length) continue;
      const place: any = pick(free);
      // Freier Bot: gerade nirgends laut Tagesplan, hat in den letzten 4 Std. nichts gepostet
      const { data: posted } = await db.from("moments").select("author_id").in("author_id", ids).gt("created_at", new Date(Date.now() - 4 * 3600e3).toISOString());
      const recentAuthors = new Set((posted ?? []).map((r: any) => r.author_id));
      const bots = shuffle(people.filter((p) => !where.get(p.user_id) && !recentAuthors.has(p.user_id)));
      const bot = bots[0];
      if (!bot) continue;
      const now = new Date().toISOString();
      // Nur "gerade da" (2 Std.), ohne demo_state: der Tagesplan bleibt unberührt.
      await db.from("spot_visits").upsert({ user_id: bot.user_id, spot_id: place.spot.id, last_visit_at: now, checked_in_at: now, recommended: true }, { onConflict: "user_id,spot_id" });
      const id = await postMoment(bot.user_id, { name: place.name, spot: place.spot }, "");
      if (id) { n++; log.push(`nearYou: ${bot.name} @ ${place.name}`); }
    }
    return n;
  }


  /**
   * Andrang-Mix (Belal 13.12.): um echte Tester (push_devices, ~1 km, letzte 3 Std.)
   * soll die Karte 8–23 Uhr immer drei Arten Orte zeigen: 2–3 volle (6–14 Bots),
   * 2–3 mit wenigen (1–2 Bots) und leere. Nur Bots ohne Tagesplan-Stop werden
   * verteilt; jeder Bot hat höchstens einen aktiven Check-in (2 Std.).
   */
  async function crowd(people: any[], where: Map<string, string | null>, log: string[]) {
    const h = berlin().hour;
    if (h < 8 || h >= 23) return 0;
    const nowMs = Date.now();
    const since = new Date(nowMs - 3 * 3600e3).toISOString();
    const { data: devs } = await db.from("push_devices").select("last_lat, last_lng, profile:profiles(is_demo)")
      .gt("seen_at", since).not("last_lat", "is", null);
    const areas = new Map<string, [number, number]>();
    for (const d of devs ?? []) if (!d.profile?.is_demo) areas.set(`${Math.round(d.last_lat * 50)}:${Math.round(d.last_lng * 50)}`, [d.last_lat, d.last_lng]);
    if (!areas.size) return 0;
    const ids = people.map((p) => p.user_id);
    const live = new Date(nowMs - 2 * 3600e3).toISOString();
    const block = Math.floor(nowMs / (3 * 3600e3)); // Auswahl bleibt ~3 Std. stabil
    const cats = h < 11 ? ["cafe", "outdoor"] : h < 14 ? ["cafe", "food", "outdoor"] : h < 18 ? ["cafe", "outdoor", "culture", "sport", "bar"] : ["bar", "food", "nightlife"];
    const used = new Set<string>(); // Bots, die in diesem Lauf schon verteilt wurden
    let n = 0;
    for (const [lat, lng] of [...areas.values()].slice(0, 2)) {
      const b = { la: 1 / 111, lo: 1 / 74 };
      // Alle Spots im Umkreis (nicht nur die Bot-Lieblingsorte), Namen wo bekannt
      const load = async () => {
        const { data } = await db.from("spots").select("id, lat, lng, category, hidden").in("category", cats)
          .gte("lat", lat - b.la).lte("lat", lat + b.la).gte("lng", lng - b.lo).lte("lng", lng + b.lo).limit(300);
        const list = (data ?? []).filter((x: any) => !x.hidden);
        const { data: names } = await db.from("demo_places").select("name, spot_id").in("spot_id", list.map((x: any) => x.id));
        const nm = new Map((names ?? []).map((x: any) => [x.spot_id, x.name]));
        return list.map((x: any) => ({ name: nm.get(x.id) ?? x.id.slice(0, 6), spot: x }));
      };
      let places = await load();
      if (places.length < 8) { await discover(lat, lng, cats, log); places = await load(); }
      if (places.length < 5) { log.push(`crowd: nur ${places.length} Orte`); continue; }
      const spotIds = places.map((x: any) => x.spot.id);
      // Aktive Bot-Check-ins aller Bots (für "ein Check-in pro Bot") und an diesen Orten
      const { data: act } = await db.from("spot_visits").select("user_id, spot_id, checked_in_at").in("user_id", ids).gt("checked_in_at", live);
      const busyBot = new Set((act ?? []).map((a: any) => a.user_id));
      const at = new Map<string, any[]>();
      for (const a of act ?? []) if (spotIds.includes(a.spot_id)) at.set(a.spot_id, [...(at.get(a.spot_id) ?? []), a]);
      // Rollen: bisher volle Orte bleiben voll, sonst stabile Zufallsauswahl je 3-Std.-Block
      const cnt = (id: string) => at.get(id)?.length ?? 0;
      const order = [...places].sort((x: any, y: any) =>
        (cnt(y.spot.id) >= 5 ? cnt(y.spot.id) : 0) - (cnt(x.spot.id) >= 5 ? cnt(x.spot.id) : 0) ||
        hash(`${x.spot.id}${block}`) - hash(`${y.spot.id}${block}`));
      const nFull = 2 + (hash(`full${block}${lat}`) < 0.5 ? 1 : 0);
      const nFew = 2 + (hash(`few${block}${lat}`) < 0.5 ? 1 : 0);
      const role = new Map<string, number>(); // Ziel-Anzahl
      order.forEach((x: any, i: number) => role.set(x.spot.id,
        i < nFull ? (cnt(x.spot.id) >= 6 && cnt(x.spot.id) <= 14 ? cnt(x.spot.id) : 6 + Math.floor(hash(`n${x.spot.id}${block}`) * 9)) : i < nFull + nFew ? 1 + (hash(`n${x.spot.id}${block}`) < 0.5 ? 1 : 0) : 0));
      const free = shuffle(people.filter((p) => !where.get(p.user_id) && !busyBot.has(p.user_id) && !used.has(p.user_id)));
      // Erst überall Überzählige abziehen (Plan-Bots bleiben unberührt), sie werden wieder frei
      for (const x of order) {
        const sid = x.spot.id;
        const want = role.get(sid) ?? 0;
        let here = at.get(sid) ?? [];
        const movable = here.filter((a: any) => !where.get(a.user_id));
        while (here.length > want && movable.length) {
          const a = movable.pop()!;
          await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", a.user_id).eq("spot_id", sid);
          here = here.filter((y: any) => y !== a);
          const p = people.find((q) => q.user_id === a.user_id);
          if (p && !used.has(p.user_id)) free.push(p);
        }
        at.set(sid, here);
      }
      for (const x of order) {
        const sid = x.spot.id;
        const want = role.get(sid) ?? 0;
        let here = at.get(sid) ?? [];
        // Volle Orte: alte Check-ins auffrischen, damit sie nicht nach 2 Std. verschwinden; etwas Wechsel
        for (const a of here) {
          const age = nowMs - Date.parse(a.checked_in_at);
          if (age > 90 * 60e3 && !where.get(a.user_id)) {
            if (Math.random() < 0.3) { await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", a.user_id).eq("spot_id", sid); here = here.filter((y: any) => y !== a); }
            else await db.from("spot_visits").update({ checked_in_at: new Date(nowMs - Math.floor(Math.random() * 20) * 60e3).toISOString() }).eq("user_id", a.user_id).eq("spot_id", sid);
          }
        }
        while (here.length < want && free.length) {
          const bot = free.shift()!;
          used.add(bot.user_id);
          const t = new Date(nowMs - Math.floor(Math.random() * 40) * 60e3).toISOString(); // nicht alle zur selben Minute
          await db.from("spot_visits").update({ checked_in_at: null }).eq("user_id", bot.user_id).not("checked_in_at", "is", null);
          await db.from("spot_visits").upsert({ user_id: bot.user_id, spot_id: sid, last_visit_at: t, checked_in_at: t, recommended: Math.random() < 0.8 }, { onConflict: "user_id,spot_id" });
          here = [...here, { user_id: bot.user_id, checked_in_at: t }];
          n++;
        }
      }
      log.push(`crowd: Bots gesamt ${people.length}, mit Plan-Ort ${people.filter((p) => where.get(p.user_id)).length}, aktiv eingecheckt ${busyBot.size}, frei übrig ${free.length}`);
      log.push(`crowd: ${order.slice(0, nFull + nFew).map((x: any) => `${x.name} ${role.get(x.spot.id)}`).join(", ")}`);
    }
    return n;
  }

  /** Gute Orte im Umkreis über Google finden (≥4,3 Sterne, ≥150 Bewertungen, keine Ketten) und merken. */
  async function discover(lat: number, lng: number, cats: string[], log: string[]) {
    const key = Deno.env.get("GOOGLE_PLACES_KEY");
    if (!key) return;
    const types: Record<string, string[]> = {
      cafe: ["cafe", "coffee_shop", "bakery", "brunch_restaurant"], food: ["restaurant"], bar: ["bar", "wine_bar", "cocktail_bar", "pub"],
      nightlife: ["night_club", "bar"], outdoor: ["park", "beer_garden", "plaza"], culture: ["museum", "art_gallery", "movie_theater"], sport: ["climbing_gym", "gym", "sports_complex"],
    };
    const included = [...new Set(cats.flatMap((c) => types[c] ?? []))].slice(0, 10);
    const res = await fetch("https://places.googleapis.com/v1/places:searchNearby", {
      method: "POST",
      headers: {
        "Content-Type": "application/json", "X-Goog-Api-Key": key,
        "X-Goog-FieldMask": "places.id,places.displayName,places.location,places.primaryType,places.types,places.rating,places.userRatingCount,places.businessStatus",
      },
      body: JSON.stringify({ includedTypes: included, maxResultCount: 20, rankPreference: "POPULARITY", languageCode: "de",
        locationRestriction: { circle: { center: { latitude: lat, longitude: lng }, radius: 1500 } } }),
    });
    if (!res.ok) { log.push(`discover: HTTP ${res.status}`); return; }
    const chain = /mc ?donald|burger king|starbucks|vapiano|l'osteria|hans im gl|backwerk|m(ü|ue)ller brot|hofpfisterei|aldi|lidl|rewe|edeka|subway|kfc|dunkin|nordsee|coffee fellows|wienerwald|block house|sausalitos|cotidiano|ihle|rischart|kamps/i;
    let added = 0;
    for (const p of (await res.json()).places ?? []) {
      const name = p.displayName?.text;
      if (!name || !p.location || chain.test(name)) continue;
      if (p.businessStatus && p.businessStatus !== "OPERATIONAL") continue;
      if ((p.rating ?? 0) < 4.3 || (p.userRatingCount ?? 0) < 150) continue;
      const { data: spot } = await db.from("spots").upsert({
        google_place_id: p.id, category: category(p.primaryType, p.types ?? []), city: "München",
        lat: p.location.latitude, lng: p.location.longitude, location_cached_at: new Date().toISOString(),
      }, { onConflict: "google_place_id" }).select("id").single();
      if (!spot) continue;
      await db.from("demo_places").upsert({ name, spot_id: spot.id });
      added++;
    }
    log.push(`discover: ${added} Orte`);
  }

  /** Bots sagen bei passenden Gesuchen zu (Interessen, Viertel, Freunde) und planen den Termin ein. */
  async function joinGesuche(people: any[], plans: Map<string, any>, day: string) {
    const nowIso = new Date().toISOString();
    const { data: open } = await db.from("meetups").select("id, host_id, activity, spot_id, starts_at, area_lat, area_lng, created_at, spot:spots(lat, lng, category), joins:meetup_joins(user_id)")
      .gt("expires_at", nowIso).limit(80);
    const byId = new Map(people.map((p) => [p.user_id, p]));
    let n = 0;
    for (const m of open ?? []) {
      const ageMin = (Date.now() - Date.parse(m.created_at)) / 60e3;
      const joins = new Set((m.joins ?? []).map((j: any) => j.user_id));
      const isBot = byId.has(m.host_id);
      // Ziel: 0-4 Zusagen bei Bot-Gesuchen, bei echten Nutzern max. 2 (damit es nicht aufdringlich wirkt)
      const target = isBot ? Math.floor(hash(m.id) * 5) : 2;
      const botJoins = [...joins].filter((u) => byId.has(u as string)).length;
      if (botJoins >= target || ageMin < 4 + botJoins * 12) continue;
      if (m.starts_at && Date.parse(m.starts_at) < Date.now() - 30 * 60e3) continue; // schon vorbei
      if (Math.random() > (isBot ? 0.35 : 0.6)) continue;
      const lat = m.spot?.lat ?? m.area_lat, lng = m.spot?.lng ?? m.area_lng;
      const fits = m.activity ? (FITS[m.activity] ?? [m.activity]) : ["Neue Leute"];
      const cands = people.filter((p) => p.user_id !== m.host_id && !joins.has(p.user_id)).map((p) => {
        let s = Math.random();
        if ((p.interests ?? []).some((x: string) => fits.includes(x))) s += 2;
        if (lat && Math.abs(p.home_lat - lat) < 0.03 && Math.abs(p.home_lng - lng) < 0.04) s += 1;
        return { p, s };
      }).sort((a, b) => b.s - a.s);
      const c = cands[0];
      if (!c || c.s < 1.2) continue;
      const { error } = await db.from("meetup_joins").upsert({ meetup_id: m.id, user_id: c.p.user_id });
      if (error) continue;
      n++;
      // Termin in den Plan übernehmen, damit der Bot dann auch wirklich dort eincheckt
      const d = plans.get(c.p.user_id);
      if (d && m.spot_id && m.starts_at && Date.parse(m.starts_at) > Date.now() && planDay(new Date(m.starts_at)) === day) {
        const from = Date.parse(m.starts_at), to = from + 100 * 60e3;
        const stops = (d.plan.stops ?? []).filter((s: any) => Date.parse(s.to) <= from || Date.parse(s.from) >= to);
        stops.push({ from: new Date(from).toISOString(), to: new Date(to).toISOString(), place: "", spot_id: m.spot_id, lat: m.spot?.lat, lng: m.spot?.lng, category: m.spot?.category ?? "other", activity: m.activity ?? "Treffen", moment: Math.random() < 0.3, caption: "" });
        stops.sort((a: any, b: any) => Date.parse(a.from) - Date.parse(b.from));
        d.plan = { ...d.plan, stops };
        await db.from("demo_days").update({ plan: d.plan }).eq("user_id", c.p.user_id).eq("day", day);
      }
    }
    return n;
  }

  /** Bots reagieren auf frische Momente anderer Bots, verteilt über die Zeit. */
  async function react(people: any[], where: Map<string, string | null>) {
    const { data: ms } = await db.from("moments").select("id, author_id, spot_id, reactions:moment_reactions(user_id)")
      .gt("created_at", new Date(Date.now() - 4 * 3600e3).toISOString()).limit(60);
    let n = 0;
    const mine = new Set(people.map((p) => p.user_id));
    for (const m of ms ?? []) {
      if (!mine.has(m.author_id)) continue; // keine Reaktionen auf echte Nutzer (keine Push-Auslöser)
      const have = (m.reactions ?? []).length;
      if (have >= 6 || Math.random() > 0.3) continue;
      const done = new Set((m.reactions ?? []).map((r: any) => r.user_id));
      const p = pick(people.filter((x) => x.user_id !== m.author_id && !done.has(x.user_id)));
      if (!p) continue;
      const emoji = where.get(p.user_id) === m.spot_id ? "🙌" : pick(["🔥", "😍", "👀", "🙌", "😂"]);
      const { error } = await db.from("moment_reactions").upsert({ moment_id: m.id, user_id: p.user_id, emoji }, { onConflict: "moment_id,user_id" });
      if (!error) n++;
    }
    return n;
  }

  async function makeList(owner: string, l: any, people: any[], log: string[]) {
    // Kein Titel doppelt, auch nicht bei verschiedenen Bots.
    const { data: ex } = await db.from("lists").select("id").ilike("title", String(l.title).slice(0, 60)).limit(1);
    if (ex?.length) return;
    const budget = { n: 6 };
    const me = people.find((p) => p.user_id === owner);
    const rows: any[] = [];
    for (const [k, pl] of (l.places ?? []).slice(0, 7).entries()) {
      const s = await spotFor(pl.name, "other", me.home_lat, me.home_lng, budget);
      if (s && !rows.some((r) => r.spot_id === s.id)) rows.push({ spot_id: s.id, position: k, note: String(pl.note).slice(0, 200) });
    }
    if (rows.length < 3) return;
    const { data: created, error } = await db.from("lists").insert({ owner_id: owner, title: String(l.title).slice(0, 60), description: String(l.description).slice(0, 200), emoji: l.emoji, is_public: true }).select("id").single();
    if (error || !created) { log.push(`Liste: ${error?.message}`); return; }
    await db.from("list_spots").upsert(rows.map((r) => ({ ...r, list_id: created.id })), { onConflict: "list_id,spot_id" });
    const fans = people.filter((p) => p.user_id !== owner && Math.random() < 0.12).map((p) => ({ user_id: p.user_id, list_id: created.id }));
    if (fans.length) await db.from("list_follows").upsert(fans, { ignoreDuplicates: true });
    log.push(`Liste: ${l.title}`);
  }

  async function makeGroup(owner: string, g: any, people: any[], log: string[]) {
    const { count } = await db.from("groups").select("id", { count: "exact", head: true }).in("owner_id", people.map((p) => p.user_id));
    if ((count ?? 0) >= 25) return;
    const { data: ex } = await db.from("groups").select("id").ilike("name", g.name).maybeSingle();
    if (ex) return;
    const { data: grp, error } = await db.from("groups").insert({ owner_id: owner, name: String(g.name).slice(0, 60), about: String(g.about).slice(0, 300), city: "München", is_public: true }).select("id").single();
    if (error || !grp) { log.push(`Community: ${error?.message}`); return; }
    await db.from("group_members").upsert({ group_id: grp.id, user_id: owner, role: "host" }, { ignoreDuplicates: true });
    const keys = (g.interests ?? []).map((x: string) => x.toLowerCase());
    const fit = people.filter((p) => p.user_id !== owner && (p.interests ?? []).some((x: string) => keys.some((k: string) => x.toLowerCase().includes(k) || k.includes(x.toLowerCase()))));
    const members = shuffle(fit).slice(0, 3 + Math.floor(Math.random() * 6));
    if (members.length) await db.from("group_members").upsert(members.map((p) => ({ group_id: grp.id, user_id: p.user_id, role: "member" })), { ignoreDuplicates: true });
    log.push(`Community: ${g.name} (${members.length + 1})`);
  }

  /** Langsames Wachstum: ab und zu tritt ein Bot einer passenden Community bei. */
  async function drift(people: any[]) {
    if (Math.random() > 0.3) return 0;
    const { data: groups } = await db.from("groups").select("id, name, about").eq("is_public", true).limit(60);
    const g: any = groups?.length ? pick(groups as any[]) : null;
    if (!g) return 0;
    const text = `${g.name} ${g.about ?? ""}`.toLowerCase();
    const fit = people.filter((p) => (p.interests ?? []).some((x: string) => text.includes(x.toLowerCase())));
    const p = fit.length ? pick(fit) : null;
    if (!p) return 0;
    const { error } = await db.from("group_members").upsert({ group_id: g.id, user_id: p.user_id, role: "member" }, { ignoreDuplicates: true });
    return error ? 0 : 1;
  }

  return { personas, life: async (o: any = {}) => {
    const r: any = await life(o);
    if (!r.error) {
      const { data: pers } = await db.from("demo_personas").select("user_id, interests");
      r.drift = await drift(pers ?? []);
    }
    return r;
  } };
}
