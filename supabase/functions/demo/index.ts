// Demo-Modus zum Testen: Bot-Profile (profiles.is_demo), kuratierte Listen und
// Momente mit Fotos von Wikimedia Commons (mit Bildnachweis in media_credit).
// Nur mit Header x-demo-secret aufrufbar (geprüft über SHA-256).
// Body: {"action": "seed" | "tick" | "clear", "count"?: 3}
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { restyle } from "./restyle.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { BOTS, LISTS, PLACES, QUOTES, CAPTIONS } from "./data.ts";
import { extraBots, GROUPS, groupChatter, dmReply, OPENERS } from "./social.ts";
import { makeLife } from "./life.ts";
import { listMedia } from "./media.ts";
import { faceCheck, faces } from "./faces.ts";
import { curated } from "./curated.ts";
import { category } from "./cats.ts";
import { budget, flush, meter } from "../_shared/budget.ts";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});
// SHA-256 des Demo-Schlüssels (der Schlüssel selbst steht nicht im Code)
const SECRET_SHA256 = "1853170d0c4ff26e7587b9365754339779eab57366234be95fd6238127bcc5fa";
const UA = { "User-Agent": "locl-demo/1.0 (https://github.com/masdjedibelal-dotcom/loclspot)" };

// ---------- Spots über Google auflösen ----------
async function resolvePlace(name: string): Promise<{ id: string; lat: number; lng: number; category: string } | null> {
  const { data: cached } = await db.from("demo_places").select("spot_id").eq("name", name).maybeSingle();
  if (cached?.spot_id) {
    const { data: s } = await db.from("spots").select("id, lat, lng, category").eq("id", cached.spot_id).single();
    if (s) return s as any;
  }
  const res = await fetch("https://places.googleapis.com/v1/places:searchText", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Goog-Api-Key": Deno.env.get("GOOGLE_PLACES_KEY")!,
      "X-Goog-FieldMask": "places.id,places.location,places.primaryType,places.types",
    },
    body: JSON.stringify({
      textQuery: `${name} München`,
      maxResultCount: 1,
      locationBias: { circle: { center: { latitude: 48.137, longitude: 11.575 }, radius: 20000 } },
    }),
  });
  const p = (await res.json()).places?.[0];
  if (!p?.location) return null;
  const cat = category(p.primaryType, p.types ?? []);
  const { data: spot, error } = await db.from("spots").upsert({
    google_place_id: p.id, category: cat, city: "München",
    lat: p.location.latitude, lng: p.location.longitude, location_cached_at: new Date().toISOString(),
  }, { onConflict: "google_place_id" }).select("id, lat, lng, category").single();
  if (error || !spot) return null;
  await db.from("demo_places").upsert({ name, spot_id: spot.id });
  return spot as any;
}

// ---------- Fotos von Wikimedia Commons ----------
async function commonsPhoto(query: string): Promise<{ url: string; credit: string } | null> {
  const u = new URL("https://commons.wikimedia.org/w/api.php");
  Object.entries({
    action: "query", format: "json", generator: "search", gsrnamespace: "6", gsrlimit: "12",
    gsrsearch: `${query} filetype:bitmap`, prop: "imageinfo", iiprop: "url|extmetadata|size", iiurlwidth: "1080",
  }).forEach(([k, v]) => u.searchParams.set(k, v));
  const r = await fetch(u, { headers: UA });
  if (!r.ok) throw new Error(`Commons ${r.status}`);
  const pages = Object.values((await r.json()).query?.pages ?? {}) as any[];
  const ok = pages
    .map((p) => p.imageinfo?.[0])
    .filter((i) => i?.thumburl && i.width >= 800 && /\.jpe?g$/i.test(new URL(i.url).pathname))
    .filter((i) => !/abfall|m%C3%BCll|muell|map|karte|plan|logo|schild|sign/i.test(new URL(i.url).pathname))
    .filter((i) => !/^(cc-by-nd|nc)/i.test(i.extmetadata?.LicenseShortName?.value ?? ""));
  if (!ok.length) return null;
  const i = ok[Math.floor(Math.random() * ok.length)];
  const strip = (s: string) => String(s ?? "").replace(/<[^>]+>/g, "").trim();
  const credit = `Foto: ${strip(i.extmetadata?.Artist?.value) || "Wikimedia Commons"} · ${strip(i.extmetadata?.LicenseShortName?.value) || "CC"} · Wikimedia Commons`;
  return { url: i.thumburl, credit: credit.slice(0, 200) };
}

const pick = <T>(a: T[]) => a[Math.floor(Math.random() * a.length)];

function slotFor(hour: number): string[] {
  if (hour < 11) return ["cafe"];
  if (hour < 15) return ["cafe", "food", "outdoor"];
  if (hour < 18) return ["outdoor", "cafe", "culture"];
  if (hour < 22) return ["food", "bar", "outdoor"];
  return ["bar", "nightlife"];
}

async function botIds(): Promise<Record<string, string>> {
  const { data } = await db.from("profiles").select("id, username").eq("is_demo", true);
  return Object.fromEntries((data ?? []).map((p: any) => [p.username, p.id]));
}

// ---------- Aktionen ----------
async function seed() {
  const log: string[] = [];
  let ids = await botIds();
  for (const b of BOTS) {
    if (ids[b.username]) continue;
    const { data, error } = await db.auth.admin.createUser({
      email: `${b.username}@demo.locl.invalid`, email_confirm: true,
      user_metadata: { full_name: b.name, demo: true },
    });
    if (error || !data.user) { log.push(`Bot ${b.username}: ${error?.message}`); continue; }
    await db.from("profiles").update({
      username: b.username, display_name: b.name, bio: b.bio, interests: b.interests,
      is_creator: !!b.creator, is_demo: true,
      avatar_url: `https://api.dicebear.com/9.x/notionists/png?seed=${b.username}&size=256`,
    }).eq("id", data.user.id);
  }
  ids = await botIds();
  const all = Object.values(ids);
  // Bots folgen einander (jeder etwa der Hälfte)
  const follows = [];
  for (const a of all) for (const b of all) if (a !== b && Math.random() < 0.5) follows.push({ follower_id: a, followee_id: b });
  if (follows.length) await db.from("follows").upsert(follows, { ignoreDuplicates: true });

  // Spots auflösen
  const spotOf: Record<string, string> = {};
  for (const name of PLACES) {
    const s = await resolvePlace(name);
    if (s) spotOf[name] = s.id; else log.push(`Ort nicht gefunden: ${name}`);
  }
  // Besuche + Empfehlungen
  const visits = [];
  for (const [user, uid] of Object.entries(ids)) {
    const mine = PLACES.filter(() => Math.random() < 0.18);
    for (const name of mine) {
      if (!spotOf[name]) continue;
      visits.push({
        user_id: uid, spot_id: spotOf[name], recommended: Math.random() < 0.8,
        quote: Math.random() < 0.6 ? pick(QUOTES) : null,
        last_visit_at: new Date(Date.now() - Math.random() * 60 * 86400e3).toISOString(),
      });
    }
  }
  if (visits.length) await db.from("spot_visits").upsert(visits, { onConflict: "user_id,spot_id" });

  // Kuratierte Listen
  for (const l of LISTS) {
    const owner = ids[l.owner];
    if (!owner) continue;
    const { data: existing } = await db.from("lists").select("id").eq("owner_id", owner).eq("title", l.title).maybeSingle();
    let listId = existing?.id;
    if (!listId) {
      const { data: created } = await db.from("lists").insert({
        owner_id: owner, title: l.title, description: l.description, emoji: l.emoji, is_public: true,
      }).select("id").single();
      listId = created?.id;
    }
    if (!listId) continue;
    const rows = l.places.filter((p) => spotOf[p.name]).map((p, i) => ({
      list_id: listId, spot_id: spotOf[p.name], position: i, note: p.note,
    }));
    if (rows.length) await db.from("list_spots").upsert(rows, { onConflict: "list_id,spot_id" });
    const fans = all.filter((x) => x !== owner && Math.random() < 0.5).map((x) => ({ user_id: x, list_id: listId }));
    if (fans.length) await db.from("list_follows").upsert(fans, { ignoreDuplicates: true });
  }
  return { bots: all.length, spots: Object.keys(spotOf).length, visits: visits.length, log };
}

// "Frag vor Ort": offene Fragen der letzten 3 h bekommt eine Demo-Antwort (als Demo markiert)
const ANSWERS = [
  "Gerade entspannt, ihr bekommt sicher einen Platz.",
  "Ziemlich voll im Moment, in einer halben Stunde wird's ruhiger.",
  "Draußen sind noch ein paar Tische frei.",
  "Lohnt sich, die Stimmung ist gut!",
  "Kleine Schlange, geht aber schnell.",
];
async function answerQuestions(users: string[]) {
  const since = new Date(Date.now() - 3 * 3600e3).toISOString();
  const { data: qs, error } = await db.from("spot_questions")
    .select("id, spot_id, user_id, answers:spot_answers(user_id)").gte("created_at", since).limit(20);
  if (error || !qs) return 0;
  let n = 0;
  for (const q of qs as any[]) {
    if (users.includes(q.user_id)) continue;
    if ((q.answers ?? []).some((a: any) => users.includes(a.user_id))) continue;
    const bot = pick(users);
    await db.from("spot_visits").upsert({
      user_id: bot, spot_id: q.spot_id, last_visit_at: new Date().toISOString(), checked_in_at: new Date().toISOString(),
    }, { onConflict: "user_id,spot_id" });
    const { error: e } = await db.from("spot_answers").insert({ question_id: q.id, user_id: bot, body: pick(ANSWERS) });
    if (!e) n++;
  }
  return n;
}

// ---------- Echte Fotos vom Ort (Belal 13.12.) ----------
// 1) Commons-Foto, das höchstens 150 m vom Ort aufgenommen wurde (frei lizenziert, mit Nachweis).
// 2) Sonst das Google-Foto des Orts, nur live in der App geladen ("gplace/<place_id>"),
//    nie gespeichert. Nur für Test-Bots (is_demo). Keine Textsuche mehr (lieferte falsche Bilder).
const usedGeo = new Set<string>();
async function geoPhoto(lat: number, lng: number): Promise<{ url: string; credit: string } | null> {
  const u = new URL("https://commons.wikimedia.org/w/api.php");
  Object.entries({
    action: "query", format: "json", generator: "geosearch", ggscoord: `${lat}|${lng}`, ggsradius: "150",
    ggsnamespace: "6", ggslimit: "30", prop: "imageinfo", iiprop: "url|extmetadata|size", iiurlwidth: "1080",
  }).forEach(([k, v]) => u.searchParams.set(k, v));
  const r = await fetch(u, { headers: UA });
  if (!r.ok) return null;
  const pages = Object.values((await r.json()).query?.pages ?? {}) as any[];
  const strip = (x: string) => String(x ?? "").replace(/<[^>]+>/g, "").trim();
  const ok = pages
    .map((p) => p.imageinfo?.[0])
    .filter((i) => i?.thumburl && i.width >= 800 && /\.jpe?g$/i.test(new URL(i.url).pathname))
    .filter((i) => !/map|karte|plan|logo|schild|sign|wappen|abfall|müll|muell|toilet|19\d\d|18\d\d/i.test(decodeURIComponent(new URL(i.url).pathname)))
    .filter((i) => {
      const lic = String(i.extmetadata?.LicenseShortName?.value ?? "");
      return /^(cc0|public domain|cc by|cc-by|pd)/i.test(lic) && !/nc|nd/i.test(lic);
    })
    .filter((i) => !usedGeo.has(i.thumburl));
  if (!ok.length) return null;
  const i = ok[Math.floor(Math.random() * Math.min(ok.length, 6))];
  usedGeo.add(i.thumburl);
  const credit = `Foto: ${strip(i.extmetadata?.Artist?.value) || "Wikimedia Commons"} · ${strip(i.extmetadata?.LicenseShortName?.value) || "CC"} · Wikimedia Commons`;
  return { url: i.thumburl, credit: credit.slice(0, 200) };
}

const USE_COMMONS = false;

/** Postet einen Moment mit echtem Foto vom Ort für einen Bot. Gibt die Moment-ID zurück. */
async function postMoment(uid: string, p: { name: string; spot: { id: string; lat: number; lng: number; category: string } }, caption: string) {
  let path: string | null = null;
  let credit = "";
  // Belal 13.12. 16:30: nur Google-Fotos vom jeweiligen Ort (Commons-Geofotos aus).
  const photo = USE_COMMONS ? await geoPhoto(p.spot.lat, p.spot.lng).catch(() => null) : null;
  if (photo) {
    const img = await fetch(photo.url, { headers: UA });
    if (img.ok) {
      const file = `${uid}/demo-${Date.now()}.jpg`;
      const up = await db.storage.from("moments").upload(file, await img.arrayBuffer(), { contentType: "image/jpeg" });
      if (!up.error) { path = file; credit = photo.credit; }
    }
  }
  if (!path) {
    const { data: sp } = await db.from("spots").select("google_place_id").eq("id", p.spot.id).maybeSingle();
    if (!sp?.google_place_id) return null;
    path = `gplace/${sp.google_place_id}`;
    credit = "Foto: Google Maps";
  }
  const { data, error } = await db.from("moments").insert({
    author_id: uid, spot_id: p.spot.id, media_path: path, media_type: "image",
    caption: (caption || pick(CAPTIONS[p.spot.category] ?? CAPTIONS.other)).slice(0, 200), media_credit: credit,
    posted_lat: p.spot.lat, posted_lng: p.spot.lng,
  }).select("id").single();
  if (error) {
    console.error("moment", error.message);
    if (!path.startsWith("gplace/")) await db.storage.from("moments").remove([path]);
    return null;
  }
  return data.id as string;
}

/** Sobald Bots Persönlichkeiten haben, übernimmt action "life" Momente, Check-ins und Gesuche. */
async function lifeActive() {
  const { count } = await db.from("demo_personas").select("user_id", { count: "exact", head: true });
  return (count ?? 0) > 0;
}

async function tick(count: number) {
  const ids = await botIds();
  const users = Object.values(ids);
  if (!users.length) return { error: "erst seed ausführen" };
  // Abgelaufene Demo-Fotos aufräumen
  const { data: old } = await db.from("moments").select("id, media_path, author_id")
    .in("author_id", users).lt("expires_at", new Date().toISOString());
  if (old?.length) {
    await db.storage.from("moments").remove(old.map((m: any) => m.media_path));
    await db.from("moments").delete().in("id", old.map((m: any) => m.id));
  }
  const answered = await answerQuestions(users);
  const { count: active } = await db.from("moments").select("id", { count: "exact", head: true }).in("author_id", users);
  const chatter = await groupTick(ids);
  const replies = await dmTick(ids);
  await meetupTick(ids);
  if (await lifeActive()) return { answered, chatter, replies, note: "Bewegung und Momente laufen über action life" };
  if ((active ?? 0) >= 60) return { skipped: "genug aktive Momente", active, answered, chatter, replies };

  const hour = Number(new Date().toLocaleString("en-US", { hour: "numeric", hour12: false, timeZone: "Europe/Berlin" }));
  if (hour >= 1 && hour < 7) return { skipped: "Nachtruhe" };
  const cats = slotFor(hour);
  const { data: places, error: perr } = await db.from("demo_places").select("name, spot:spots(id, lat, lng, category)");
  const fitting = (places ?? []).filter((p: any) => p.spot && cats.includes(p.spot.category));
  const made: string[] = [];
  const why: string[] = perr ? [`Orte: ${perr.message}`] : fitting.length ? [] : [`keine passenden Orte (${(places ?? []).length})`];
  for (let n = 0; n < count && fitting.length; n++) {
    const p: any = pick(fitting);
    const uid = pick(users);
    const photo = (await commonsPhoto(p.name + " München")) ?? (await commonsPhoto(`Munich ${p.spot.category}`));
    if (!photo) { why.push(`kein Foto: ${p.name}`); continue; }
    const img = await fetch(photo.url, { headers: UA });
    if (!img.ok) { why.push(`Bild ${img.status}`); continue; }
    const path = `${uid}/demo-${Date.now()}.jpg`;
    const up = await db.storage.from("moments").upload(path, await img.arrayBuffer(), { contentType: "image/jpeg" });
    if (up.error) { why.push(`Upload: ${up.error.message}`); continue; }
    const { error } = await db.from("moments").insert({
      author_id: uid, spot_id: p.spot.id, media_path: path, media_type: "image",
      caption: pick(CAPTIONS[p.spot.category] ?? CAPTIONS.other), media_credit: photo.credit,
      posted_lat: p.spot.lat, posted_lng: p.spot.lng,
    });
    if (error) { why.push(`Moment: ${error.message}`); await db.storage.from("moments").remove([path]); continue; }
    // "Ich bin hier" für ein, zwei andere Bots am selben Ort
    const others = users.filter((u) => u !== uid && Math.random() < 0.15);
    for (const o of [uid, ...others]) {
      await db.from("spot_visits").upsert({
        user_id: o, spot_id: p.spot.id, recommended: true,
        last_visit_at: new Date().toISOString(), checked_in_at: new Date().toISOString(),
      }, { onConflict: "user_id,spot_id" });
    }
    // Andere Bots reagieren
    const { data: mom } = await db.from("moments").select("id").eq("media_path", path).maybeSingle();
    if (mom?.id) {
      const fans = users.filter((u) => u !== uid && Math.random() < 0.25)
        .map((u) => ({ moment_id: mom.id, user_id: u, emoji: pick(["🔥", "😍", "👀", "🙌"]) }));
      if (fans.length) await db.from("moment_reactions").upsert(fans, { onConflict: "moment_id,user_id" });
    }
    made.push(p.name);
  }
  // "Ich komm vorbei": ein, zwei Bots planen einen passenden Spot
  for (let k = 0; k < 2 && fitting.length; k++) {
    const p: any = pick(fitting);
    const arrive = new Date(Date.now() + (15 + Math.floor(Math.random() * 75)) * 60e3).toISOString();
    await db.from("spot_plans").upsert({ user_id: pick(users), spot_id: p.spot.id, arrive_at: arrive }, { onConflict: "user_id,spot_id" });
  }
  await db.from("spot_plans").delete().lt("arrive_at", new Date(Date.now() - 3 * 3600e3).toISOString());
  return { posted: made, answered, chatter, replies, why };
}

// ---------- Soziales: mehr Bots, Gruppen, Chats, Freunde ----------
async function createBot(b: { username: string; name: string; bio: string; interests: string[] }) {
  const { data, error } = await db.auth.admin.createUser({
    email: `${b.username}@demo.locl.invalid`, email_confirm: true,
    user_metadata: { full_name: b.name, demo: true },
  });
  if (error || !data.user) return null;
  await db.from("profiles").update({
    username: b.username, display_name: b.name, bio: b.bio, interests: b.interests, is_demo: true,
    avatar_url: `https://api.dicebear.com/9.x/notionists/png?seed=${b.username}&size=256`,
  }).eq("id", data.user.id);
  return data.user.id;
}


async function social(friendId?: string) {
  const log: string[] = [];
  let ids = await botIds();
  for (const b of extraBots()) if (!ids[b.username]) { if (!(await createBot(b))) log.push(`Bot ${b.username} fehlgeschlagen`); }
  ids = await botIds();
  const users = Object.values(ids);
  const { data: places } = await db.from("demo_places").select("name, spot_id");
  const spotIds = (places ?? []).map((p: any) => p.spot_id);
  // Besuche + Listen der neuen Bots
  const extra = extraBots().map((b) => ids[b.username]).filter(Boolean);
  const visits = [];
  for (const u of extra) for (const sid of spotIds) if (Math.random() < 0.12) visits.push({
    user_id: u, spot_id: sid, recommended: Math.random() < 0.7, quote: Math.random() < 0.5 ? pick(QUOTES) : null,
    last_visit_at: new Date(Date.now() - Math.random() * 40 * 86400e3).toISOString(),
  });
  if (visits.length) await db.from("spot_visits").upsert(visits, { onConflict: "user_id,spot_id" });
  // Keine Zufallslisten mehr: Listen nur noch mit passenden Orten (LISTS oder Tagespläne).
  // Bots folgen sich gegenseitig (dichter)
  const follows = [];
  for (const a of extra) for (const b of users) if (a !== b && Math.random() < 0.2) follows.push({ follower_id: a, followee_id: b });
  if (follows.length) await db.from("follows").upsert(follows, { ignoreDuplicates: true });
  // Gruppen mit Mitgliedern und erstem Chat-Verlauf
  const placeNames = (places ?? []).map((p: any) => p.name);
  const chats: Promise<number>[] = [];
  for (const g of GROUPS) {
    let { data: grp } = await db.from("groups").select("id").eq("name", g.name).maybeSingle();
    if (!grp) {
      const owner = pick(users);
      const { data: created } = await db.from("groups").insert({ owner_id: owner, name: g.name, about: g.about, city: "München", is_public: true }).select("id").single();
      grp = created;
      if (!grp) { log.push(`Gruppe ${g.name} fehlgeschlagen`); continue; }
      await db.from("group_members").upsert({ group_id: grp.id, user_id: owner, role: "host" }, { ignoreDuplicates: true });
    }
    const members = users.filter(() => Math.random() < 0.35);
    if (members.length) await db.from("group_members").upsert(members.map((u) => ({ group_id: grp!.id, user_id: u, role: "member" })), { ignoreDuplicates: true });
    const { count } = await db.from("group_messages").select("id", { count: "exact", head: true }).eq("group_id", grp.id);
    if ((count ?? 0) < 5) chats.push(postChatter(grp.id, g, 14, placeNames, true));
  }
  const posted = (await Promise.all(chats)).reduce((x, y) => x + y, 0);
  log.push(`Chat-Nachrichten: ${posted}`);
  // Freundschaften und erste DMs für einen echten Nutzer (nur auf ausdrücklichen Wunsch)
  if (friendId) {
    const { data: real } = await db.from("profiles").select("id, is_demo").eq("id", friendId).maybeSingle();
    if (real && !real.is_demo) {
      const friends = [...users].sort(() => Math.random() - 0.5).slice(0, 12);
      await db.from("follows").upsert(friends.flatMap((b) => [
        { follower_id: b, followee_id: friendId }, { follower_id: friendId, followee_id: b },
      ]), { ignoreDuplicates: true });
      for (const g of ["Neu in München", "Brunch Club", "Afterwork Drinks"]) {
        const { data: grp } = await db.from("groups").select("id").eq("name", g).maybeSingle();
        if (grp) await db.from("group_members").upsert({ group_id: grp.id, user_id: friendId, role: "member" }, { ignoreDuplicates: true });
      }
      const { count: dms } = await db.from("direct_messages").select("id", { count: "exact", head: true }).eq("recipient_id", friendId);
      if (!dms) for (let k = 0; k < 3; k++) {
        await db.from("direct_messages").insert({ sender_id: friends[k], recipient_id: friendId, body: OPENERS[k % OPENERS.length],
          created_at: new Date(Date.now() - (k + 1) * 17 * 60e3).toISOString() });
      }
      log.push(`Freunde: ${friends.length}`);
    }
  }
  return { bots: users.length, log };
}

async function postChatter(groupId: string, g: { name: string; vibe: string }, n: number, places: string[], backfill = false) {
  const { data: mem } = await db.from("group_members").select("user_id, profile:profiles(display_name, is_demo)").eq("group_id", groupId);
  const bots = (mem ?? []).filter((m: any) => m.profile?.is_demo);
  if (bots.length < 2) return 0;
  const cast = [...bots].sort(() => Math.random() - 0.5).slice(0, 8);
  const { data: recent } = await db.from("group_messages").select("body, sender:profiles!group_messages_user_id_fkey(display_name)")
    .eq("group_id", groupId).order("created_at", { ascending: false }).limit(12);
  const hist = (recent ?? []).reverse().map((r: any) => `${r.sender?.display_name ?? "?"}: ${r.body}`);
  const msgs = await groupChatter(g, cast.map((c: any) => c.profile.display_name), n, hist, places);
  const now = Date.now();
  const rows = msgs.map((m: any, i: number) => ({
    group_id: groupId, user_id: cast[m.who].user_id, body: String(m.text).slice(0, 1000),
    created_at: new Date(backfill ? now - (msgs.length - i) * (8 + Math.random() * 20) * 60e3 : now - (msgs.length - i) * 40e3).toISOString(),
  }));
  if (rows.length) await db.from("group_messages").insert(rows);
  return rows.length;
}

async function groupTick(ids: Record<string, string>) {
  const hour = Number(new Date().toLocaleString("en-US", { hour: "numeric", hour12: false, timeZone: "Europe/Berlin" }));
  if (hour >= 1 && hour < 8) return 0;
  const { data: places } = await db.from("demo_places").select("name");
  const names = (places ?? []).map((p: any) => p.name);
  let n = 0;
  // Alle Communities von Bots (auch selbst gegründete), aktive häufiger
  const { data: all } = await db.from("groups").select("id, name, about, owner:profiles!groups_owner_id_fkey(is_demo)").eq("is_public", true);
  const mine = (all ?? []).filter((g: any) => g.owner?.is_demo);
  for (const g of [...mine].sort(() => Math.random() - 0.5).slice(0, 2)) {
    const vibe = GROUPS.find((x) => x.name === g.name)?.vibe ?? g.about ?? g.name;
    n += await postChatter(g.id, { name: g.name, vibe }, 2 + Math.floor(Math.random() * 3), names);
  }
  return n;
}

/** Bots antworten auf DMs echter Nutzer. */
const MEETUP_NOTES = [
  "Bin allein hier, wer hat Lust auf ein Getränk?", "Spontan Feierabendbier, komm dazu!",
  "Neu in der Stadt und suche Leute zum Quatschen", "Kurze Runde Spazieren, danach Kaffee?",
  "Sitze draußen, Platz ist noch frei", "Wer mag mit, Brettspiel dabei", "Sonnenuntergang schauen, wer kommt?",
  "Nach dem Sport noch was essen, wer ist dabei?",
];

async function meetupTick(ids: Record<string, string>) {
  const bots = Object.values(ids);
  const botSet = new Set(bots);
  const hour = Number(new Date().toLocaleString("en-US", { hour: "numeric", hour12: false, timeZone: "Europe/Berlin" }));
  let made = 0, joined = 0;
  // Bots sagen bei Treffen echter Leute zu (max. 2 Bots pro Treffen).
  const since = new Date(Date.now() - 3 * 3600e3).toISOString();
  const { data: open } = await db.from("meetups").select("id, host_id, created_at, joins:meetup_joins(user_id)").gte("starts_at", since);
  const live = await lifeActive(); // mit Demo-Leben sagen Bots passend zu ihren Interessen zu (action life)
  for (const m of live ? [] : open ?? []) {
    if (botSet.has(m.host_id)) continue;
    const botJoins = (m.joins ?? []).filter((j: any) => botSet.has(j.user_id)).length;
    const ageMin = (Date.now() - new Date(m.created_at).getTime()) / 60e3;
    if (botJoins >= 2 || ageMin < 2 + botJoins * 6) continue;
    await db.from("meetup_joins").upsert({ meetup_id: m.id, user_id: pick(bots) });
    joined++;
  }
  // Immer ein paar offene Bot-Treffen, außer nachts (nur ohne Demo-Leben; dort posten Bots ihre eigenen Gesuche).
  if (hour >= 8 && hour < 24 && !(await lifeActive())) {
    const botOpen = (open ?? []).filter((m: any) => botSet.has(m.host_id)).length;
    if (botOpen < 4) {
      const { data: places } = await db.from("demo_places").select("spot_id");
      const p = places?.length ? pick(places) : null;
      if (p) {
        const host = pick(bots);
        const { data: mu } = await db.from("meetups").insert({
          host_id: host, spot_id: p.spot_id, note: pick(MEETUP_NOTES),
          starts_at: new Date(Date.now() + Math.floor(Math.random() * 90) * 60e3).toISOString(),
        }).select("id").single();
        if (mu) {
          made++;
          const others = bots.filter((b) => b !== host).sort(() => Math.random() - 0.5).slice(0, Math.floor(Math.random() * 3));
          for (const o of others) await db.from("meetup_joins").upsert({ meetup_id: mu.id, user_id: o });
        }
      }
    }
  }
  return { made, joined };
}

async function dmTick(ids: Record<string, string>) {
  const bots = new Set(Object.values(ids));
  const since = new Date(Date.now() - 2 * 86400e3).toISOString();
  const { data: incoming } = await db.from("direct_messages").select("sender_id, recipient_id, created_at")
    .in("recipient_id", [...bots]).gte("created_at", since).order("created_at", { ascending: false }).limit(50);
  const pairs = new Map<string, any>();
  for (const m of incoming ?? []) if (!bots.has(m.sender_id)) pairs.set(`${m.recipient_id}|${m.sender_id}`, m);
  let n = 0;
  for (const [key] of pairs) {
    const [bot, human] = key.split("|");
    const { data: conv } = await db.from("direct_messages").select("sender_id, body, created_at")
      .or(`and(sender_id.eq.${bot},recipient_id.eq.${human}),and(sender_id.eq.${human},recipient_id.eq.${bot})`)
      .order("created_at", { ascending: true }).limit(30);
    const last = conv?.[conv.length - 1];
    if (!last || last.sender_id === bot) continue;
    const { data: prof } = await db.from("profiles").select("display_name, bio").eq("id", bot).single();
    const reply = await dmReply({ name: prof?.display_name ?? "Bot", bio: prof?.bio ?? "" },
      (conv ?? []).map((c: any) => ({ mine: c.sender_id === bot, text: c.body })));
    if (reply) { await db.from("direct_messages").insert({ sender_id: bot, recipient_id: human, body: reply }); n++; }
  }
  return n;
}

async function clear() {
  const users = Object.values(await botIds());
  const { data: ms } = await db.from("moments").select("media_path").in("author_id", users);
  if (ms?.length) await db.storage.from("moments").remove(ms.map((m: any) => m.media_path));
  for (const u of users) await db.auth.admin.deleteUser(u);
  await db.from("demo_places").delete().neq("name", "");
  return { removed: users.length };
}

Deno.serve(async (req) => {
  const given = new TextEncoder().encode(req.headers.get("x-demo-secret") ?? "");
  const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", given)))
    .map((b) => b.toString(16).padStart(2, "0")).join("");
  if (hash !== SECRET_SHA256) {
    return Response.json({ error: "nicht erlaubt" }, { status: 401 });
  }
  let body: any = {};
  try { body = await req.json(); } catch { /* leer */ }
  // Globales Kostenbudget (Belal 14.12.): Demo-Bots sind das Erste, was pausiert.
  // Ab "soft" in einem Topf laufen die Cron-Aktionen (tick, dm, life) nicht mehr.
  meter(db);
  const cron = !body.action || ["tick", "dm", "life"].includes(body.action);
  if (cron) {
    const b = await budget(db);
    if (b.claude !== "ok" || b.google !== "ok") return Response.json({ skipped: "budget", ...b });
  }
  try {
    const life = makeLife({ db, resolvePlace, postMoment, createBot });
    const out = body.action === "seed" ? await seed()
      : body.action === "personas" ? await life.personas(Number(body.target) || 0)
      : body.action === "life" ? await (async () => {
          const r: any = await life.life({ plan: body.plan !== false });
          // Neue Bot-Listen bekommen gleich Titelbild, Notizen und Fotos
          if ((r.log ?? []).some((x: string) => x.startsWith("Liste:") || x.startsWith("Community:"))) r.media = await listMedia(db, { videos: 0 });
          return r;
        })()
      : body.action === "restyle" ? await restyle(db)
      : body.action === "facecheck" ? await faceCheck(db)
      : body.action === "faces" ? await faces(db, Math.min(Number(body.max) || 8, 15))
      : body.action === "listmedia" ? await listMedia(db, { videos: Number(body.videos ?? 0), force: !!body.force })
      : body.action === "curated" ? await curated(db, { write: !!body.write })
      : body.action === "clear" ? await clear()
      : body.action === "social" ? await social(typeof body.friend === "string" ? body.friend : undefined)
      : body.action === "dm" ? await (async () => { const ids = await botIds(); return { replies: await dmTick(ids), meetups: await meetupTick(ids) }; })()
      : await tick(Math.min(Number(body.count) || 2, 5));
    await flush();
    return Response.json(out);
  } catch (e) {
    await flush();
    console.error(e);
    return Response.json({ error: String(e) }, { status: 500 });
  }
});
