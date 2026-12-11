// Demo-Modus zum Testen: Bot-Profile (profiles.is_demo), kuratierte Listen und
// Momente mit Fotos von Wikimedia Commons (mit Bildnachweis in media_credit).
// Nur mit Header x-demo-secret aufrufbar (geprüft über SHA-256).
// Body: {"action": "seed" | "tick" | "clear", "count"?: 3}
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { BOTS, LISTS, PLACES, QUOTES, CAPTIONS } from "./data.ts";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});
// SHA-256 des Demo-Schlüssels (der Schlüssel selbst steht nicht im Code)
const SECRET_SHA256 = "1853170d0c4ff26e7587b9365754339779eab57366234be95fd6238127bcc5fa";
const UA = { "User-Agent": "locl-demo/1.0 (https://github.com/masdjedibelal-dotcom/loclspot)" };

function category(t: string): string {
  const x = t ?? "";
  if (/cafe|coffee|bakery|breakfast|brunch|tea_house|dessert|confectionery/.test(x)) return "cafe";
  if (/night_club|live_music/.test(x)) return "nightlife";
  if (/beer_garden/.test(x)) return "outdoor";
  if (/bar|pub/.test(x)) return "bar";
  if (/park|beach|garden|hiking|lake|river|market|plaza|tourist_attraction|observation/.test(x)) return "outdoor";
  if (/museum|gallery|theater|cinema/.test(x)) return "culture";
  if (/restaurant|food|meal/.test(x)) return "food";
  return "other";
}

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
  const cat = category([p.primaryType, ...(p.types ?? [])].join(" "));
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
  if ((active ?? 0) >= 30) return { skipped: "genug aktive Momente", active, answered };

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
  return { posted: made, answered, why };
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
  try {
    const out = body.action === "seed" ? await seed()
      : body.action === "clear" ? await clear()
      : await tick(Math.min(Number(body.count) || 2, 5));
    return Response.json(out);
  } catch (e) {
    console.error(e);
    return Response.json({ error: String(e) }, { status: 500 });
  }
});
