// Push-Mitteilungen über Apple Push (APNs), ausgelöst von Datenbank-Triggern
// (public.push_enqueue → pg_net). Geprüft über das Header-Geheimnis aus dem Vault.
// Secrets: APNS_KEY_P8, APNS_KEY_ID, APNS_TEAM_ID (setzt Belal bzw. Claude).
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const TOPIC = "com.masdjedi.locl";

type Msg = { title: string; body: string; data: Record<string, string> };

// Einladungen tragen am Ende "⟦spot:<id>|<zeit>⟧": nicht im Push zeigen.
function plain(body: string): string {
  if (/⟦item:event\|[^⟧]*⟧/.test(body)) { const t = body.replace(/\n?⟦item:[^⟧]*⟧/, "").trim(); return t ? `Event geteilt: ${t}` : "Hat ein Event geteilt"; }
  if (/⟦item:meetup\|[^⟧]*⟧/.test(body)) { const t = body.replace(/\n?⟦item:[^⟧]*⟧/, "").trim(); return t ? `Aktivität vorgeschlagen: ${t}` : "Hat eine Aktivität vorgeschlagen"; }
  if (!/⟦spot:[^⟧]*⟧/.test(body)) return body;
  const t = body.replace(/\n?⟦spot:[^⟧]*⟧/, "").trim();
  if (/⟦spot:[^|⟧]+\|tipp⟧/.test(body)) return t ? `📍 Spot-Tipp: ${t}` : "📍 Hat einen Spot geteilt";
  return t ? `📍 Einladung: ${t}` : "📍 Lädt dich zu einem Spot ein";
}

// ---------------------------------------------------------------- APNs
let jwtCache: { token: string; at: number } | null = null;

function b64url(buf: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof buf === "string" ? new TextEncoder().encode(buf) : new Uint8Array(buf as ArrayBuffer);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function apnsJwt(): Promise<string | null> {
  const p8 = Deno.env.get("APNS_KEY_P8");
  const kid = Deno.env.get("APNS_KEY_ID");
  const team = Deno.env.get("APNS_TEAM_ID") ?? "C2J6T7FN33";
  if (!p8 || !kid) return null;
  if (jwtCache && Date.now() - jwtCache.at < 45 * 60 * 1000) return jwtCache.token;
  // Zeilenumbrüche (echt oder als "\n" eingefügt) und Kopf-/Fußzeilen entfernen.
  const pem = p8.replace(/\\n/g, "").replace(/-----[^-]+-----/g, "").replace(/[^A-Za-z0-9+/=]/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "ES256", kid }));
  const claims = b64url(JSON.stringify({ iss: team, iat: Math.floor(Date.now() / 1000) }));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${claims}`));
  const token = `${head}.${claims}.${b64url(sig)}`;
  jwtCache = { token, at: Date.now() };
  return token;
}

const CATEGORY: Record<string, string> = {
  dm: "messages", dm_request: "messages", meetup_msg: "messages",
  meetup_join: "activity", meetup_reminder: "activity", meetup_after: "activity", weekend: "activity",
  follow: "follows", nearby: "nearby", activity_nearby: "nearby", want_nearby: "nearby",
  gesuch_request: "activity", gesuch_accepted: "activity",
  list_update: "lists",
};

// Eigene Einstellungen: Kategorie aus oder Ruhezeit -> kein Push. Fehlt die Tabelle, wird gesendet.
async function allowed(userId: string, kind: string) {
  try {
    const { data } = await db.from("user_settings").select("push_prefs, quiet_start, quiet_end, tz_offset_min").eq("user_id", userId).maybeSingle();
    if (!data) return true;
    const cat = CATEGORY[kind];
    if (cat && data.push_prefs?.[cat] === false) return false;
    if (data.quiet_start != null && data.quiet_end != null) {
      const local = new Date(Date.now() + (data.tz_offset_min ?? 60) * 60000).getUTCHours();
      const a = data.quiet_start, b = data.quiet_end;
      const inQuiet = a <= b ? local >= a && local < b : local >= a || local < b;
      if (inQuiet) return false;
    }
    return true;
  } catch (_) {
    return true;
  }
}

async function sendTo(userId: string, kind: string, msg: Msg, ref?: string) {
  if (kind !== "selftest" && !(await allowed(userId, kind))) return 0;
  const { data: devices } = await db.from("push_devices").select("token").eq("user_id", userId);
  if (!devices?.length) return 0;
  // Belal 14.12.: Zahl am App-Icon = ungelesene Chats + offene Gesuch-Anfragen.
  let badge: number | undefined;
  try {
    const { data: b } = await db.rpc("badge_count", { p_user: userId });
    const row = Array.isArray(b) ? b[0] : b;
    if (row) badge = Number(row.chats ?? 0) + Number(row.requests ?? 0);
  } catch (_) { /* ohne Zahl senden */ }
  const jwt = await apnsJwt();
  if (!jwt) {
    console.log("push: APNS-Schlüssel fehlt noch");
    return 0;
  }
  let sent = 0;
  for (const d of devices) {
    const res = await fetch(`https://api.push.apple.com/3/device/${d.token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${jwt}`,
        "apns-topic": TOPIC,
        "apns-push-type": "alert",
        "apns-priority": "10",
        "content-type": "application/json",
      },
      body: JSON.stringify({ aps: { alert: { title: msg.title, body: msg.body }, sound: "default", ...(badge != null ? { badge } : {}) }, ...msg.data }),
    });
    if (res.ok) sent++;
    else {
      const err = await res.text();
      console.log("push: apns", res.status, err);
      if (res.status === 410 || err.includes("BadDeviceToken") || err.includes("Unregistered")) {
        await db.from("push_devices").delete().eq("token", d.token);
      }
    }
  }
  if (sent) await db.from("push_log").insert({ user_id: userId, kind, ref: ref ?? null });
  return sent;
}

// ---------------------------------------------------------------- Hilfen
async function person(id: string) {
  const { data } = await db.from("profiles").select("id, display_name, username, is_demo").eq("id", id).maybeSingle();
  return data as { id: string; display_name: string | null; username: string | null; is_demo: boolean } | null;
}
const nameOf = (p: { display_name: string | null; username: string | null } | null) =>
  (p?.display_name?.trim() || p?.username || "Jemand").split(" ")[0];

async function blocked(a: string, b: string) {
  const { count } = await db.from("blocks").select("blocker_id", { count: "exact", head: true })
    .or(`and(blocker_id.eq.${a},blocked_id.eq.${b}),and(blocker_id.eq.${b},blocked_id.eq.${a})`);
  return (count ?? 0) > 0;
}
async function follows(a: string, b: string) {
  const { count } = await db.from("follows").select("follower_id", { count: "exact", head: true }).eq("follower_id", a).eq("followee_id", b);
  return (count ?? 0) > 0;
}
async function recently(userId: string, kind: string, minutes: number, ref?: string) {
  let q = db.from("push_log").select("id", { count: "exact", head: true }).eq("user_id", userId).eq("kind", kind)
    .gte("sent_at", new Date(Date.now() - minutes * 60000).toISOString());
  if (ref) q = q.eq("ref", ref);
  const { count } = await q;
  return (count ?? 0) > 0;
}
function km(aLat: number, aLng: number, bLat: number, bLng: number) {
  const r = 6371, dLat = (bLat - aLat) * Math.PI / 180, dLng = (bLng - aLng) * Math.PI / 180;
  const x = Math.sin(dLat / 2) ** 2 + Math.cos(aLat * Math.PI / 180) * Math.cos(bLat * Math.PI / 180) * Math.sin(dLng / 2) ** 2;
  return 2 * r * Math.asin(Math.sqrt(x));
}

// Teilnehmer einer Aktivität: Ersteller + Zusagen (nicht "interessiert").
async function participants(meetupId: string, hostId: string) {
  const { data } = await db.from("meetup_joins").select("user_id").eq("meetup_id", meetupId).eq("status", "going");
  return [hostId, ...(data ?? []).map((x) => x.user_id as string)];
}
const berlin = (d: Date, o: Intl.DateTimeFormatOptions) => d.toLocaleString("de-DE", { timeZone: "Europe/Berlin", ...o });

// Alle 10 Minuten aus pg_cron (push_cron): Erinnerung, "Wie war's?", Donnerstag-Push.
async function cron() {
  const now = Date.now();
  const iso = (m: number) => new Date(now + m * 60000).toISOString();
  // 1) Erinnerung ca. 2 Std vorher
  const { data: soon } = await db.from("meetups").select("id, host_id, activity, starts_at")
    .gte("starts_at", iso(100)).lt("starts_at", iso(130));
  for (const m of soon ?? []) {
    const at = berlin(new Date(m.starts_at), { hour: "2-digit", minute: "2-digit" });
    for (const u of await participants(m.id, m.host_id)) {
      if (await recently(u, "meetup_reminder", 24 * 60, m.id)) continue;
      await sendTo(u, "meetup_reminder", {
        title: `Heute um ${at}: ${m.activity ?? "deine Aktivität"}`,
        body: "In 2 Stunden geht's los. Im Chat siehst du, wer kommt.",
        data: { type: "meetup", id: m.id },
      }, m.id);
    }
  }
  // 2) "Wie war's?" 2 bis 3 Std nach Start
  const { data: past } = await db.from("meetups").select("id, host_id, activity, starts_at")
    .gte("starts_at", iso(-180)).lt("starts_at", iso(-120));
  for (const m of past ?? []) {
    for (const u of await participants(m.id, m.host_id)) {
      if (await recently(u, "meetup_after", 24 * 60, m.id)) continue;
      await sendTo(u, "meetup_after", {
        title: `Wie war ${m.activity ?? "eure Aktivität"}?`,
        body: "Teil ein Foto als Moment und bleib mit den Leuten in Kontakt.",
        data: { type: "meetup_after", id: m.id },
      }, m.id);
    }
  }
  // 3) Donnerstag 18 Uhr: "Dein Wochenende"
  const d = new Date(now);
  const wd = berlin(d, { weekday: "short" });
  const hr = Number(berlin(d, { hour: "2-digit", hour12: false }));
  if (wd.startsWith("Do") && hr === 18) {
    const { data: devs } = await db.from("push_devices").select("user_id");
    const users = [...new Set((devs ?? []).map((x) => x.user_id as string))];
    for (const u of users) {
      if (await recently(u, "weekend", 6 * 24 * 60)) continue;
      const p = await person(u);
      if (!p || p.is_demo) continue;
      await sendTo(u, "weekend", {
        title: "Am Wochenende was vor?",
        body: "Schau, was in deiner Nähe ansteht und wer mitkommt.",
        data: { type: "weekend" },
      });
    }
  }
  // 4) Neue offene Aktivität in der Nähe, die zu deinen Interessen passt (Texte-Review 13.12.).
  //    Höchstens einmal am Tag pro Person, nur Aktivitäten ohne Gruppe, nicht von Demo-Bots.
  const { data: fresh } = await db.from("meetups")
    .select("id, host_id, activity, starts_at, spot_id, area_lat, area_lng, spots_needed")
    .is("group_id", null).gte("created_at", iso(-10)).gt("expires_at", iso(0));
  if (fresh?.length) {
    const since = new Date(now - 3 * 3600 * 1000).toISOString();
    const { data: devs } = await db.from("push_devices").select("user_id, last_lat, last_lng")
      .gte("seen_at", since).not("last_lat", "is", null);
    for (const m of fresh) {
      if (!m.activity) continue;
      const host = await person(m.host_id);
      if (!host || host.is_demo) continue;
      let lat = m.area_lat as number | null, lng = m.area_lng as number | null;
      let cat: string | null = null;
      if (m.spot_id) {
        const { data: sp } = await db.from("spots").select("lat, lng, category").eq("id", m.spot_id).maybeSingle();
        if (sp?.lat) { lat = sp.lat; lng = sp.lng; }
        cat = (sp?.category as string | null) ?? null;
      }
      if (lat == null || lng == null) continue;
      const { count: going } = await db.from("meetup_joins").select("user_id", { count: "exact", head: true })
        .eq("meetup_id", m.id).eq("status", "going");
      const left = m.spots_needed != null ? Math.max(0, m.spots_needed - (going ?? 0)) : null;
      if (left === 0) continue;
      const act = String(m.activity).toLowerCase();
      const done = new Set<string>();
      for (const d of devs ?? []) {
        const u = d.user_id as string;
        if (u === m.host_id || done.has(u)) continue;
        if (km(d.last_lat, d.last_lng, lat, lng) > 2) continue;
        const { data: prof } = await db.from("profiles").select("interests").eq("id", u).maybeSingle();
        const ints = ((prof?.interests ?? []) as string[]).map((x) => x.toLowerCase());
        // Personalisierung (16.12.): passt auch, wenn die Art des Ortes zu
        // deinem Geschmack gehört (taste_profile, nur wenn eingeschaltet).
        if (!ints.some((i) => i.length > 2 && act.includes(i)) && !(await tasteLikes(u, cat))) continue;
        if (await recently(u, "activity_nearby", 24 * 60)) continue;
        if (await blocked(u, m.host_id)) continue;
        done.add(u);
        const at = m.starts_at ? ` um ${berlin(new Date(m.starts_at), { hour: "2-digit", minute: "2-digit" })}` : "";
        await sendTo(u, "activity_nearby", {
          title: `${nameOf(host)} startet ${m.activity}${at}`,
          body: left != null ? `Noch ${left} ${left === 1 ? "Platz" : "Plätze"} frei. Kommst du mit?` : "Kommst du mit?",
          data: { type: "meetup", id: m.id },
        }, m.id);
      }
    }
  }
}

// Personalisierung (16.12.): mag die Person diese Kategorie deutlich?
// Fehlt die Tabelle oder ist der Schalter aus: nein.
async function tasteLikes(userId: string, cat: string | null) {
  if (!cat) return false;
  try {
    const { data: st } = await db.from("user_settings").select("personalize").eq("user_id", userId).maybeSingle();
    if (st && st.personalize === false) return false;
    const { data } = await db.from("taste_profile").select("cats").eq("user_id", userId).maybeSingle();
    return Number((data?.cats as Record<string, number> | null)?.[cat] ?? 0) >= 6;
  } catch (_) {
    return false;
  }
}

// 6) "Will ich hin" in der Nähe (Personalisierung 16.12.): wer gerade
//    höchstens 500 m von einem Ort auf seiner Will-ich-hin-Liste ist, bekommt
//    einen Hinweis. Höchstens einmal pro Woche, 10 bis 21 Uhr.
async function wantNearby(now: number) {
  const hr = Number(berlin(new Date(now), { hour: "2-digit", hour12: false }));
  if (hr < 10 || hr > 21) return;
  const since = new Date(now - 20 * 60 * 1000).toISOString();
  const { data: devs } = await db.from("push_devices").select("user_id, last_lat, last_lng")
    .gte("seen_at", since).not("last_lat", "is", null);
  const done = new Set<string>();
  for (const d of devs ?? []) {
    const u = d.user_id as string;
    if (done.has(u)) continue;
    done.add(u);
    const { data: st } = await db.from("user_settings").select("personalize").eq("user_id", u).maybeSingle();
    if (st && st.personalize === false) continue;
    const { data: want } = await db.from("fav_spots").select("spot_id, spots(name, lat, lng)").eq("user_id", u).eq("kind", "want").limit(80);
    const near = (want ?? []).map((w: any) => ({ id: w.spot_id as string, s: w.spots }))
      .filter((w) => w.s?.lat != null && w.s?.name && km(d.last_lat, d.last_lng, w.s.lat, w.s.lng) <= 0.5)
      .sort((a, b) => km(d.last_lat, d.last_lng, a.s.lat, a.s.lng) - km(d.last_lat, d.last_lng, b.s.lat, b.s.lng));
    if (!near.length) continue;
    if (await recently(u, "want_nearby", 7 * 24 * 60)) continue;
    const w = near[0];
    const mins = Math.max(1, Math.round(km(d.last_lat, d.last_lng, w.s.lat, w.s.lng) * 12));
    await sendTo(u, "want_nearby", {
      title: `${w.s.name} ist ${mins} Min. von dir`,
      body: "Steht auf deiner Will-ich-hin-Liste. Heute hin?",
      data: { type: "spot", id: w.id },
    }, w.id);
  }
}

// 5) Gespeicherte Listen bekommen neue Orte (Belal 15.12., "wie Playlists").
//    Erst senden, wenn 20 Min. lang nichts mehr dazukam (wer kuratiert, fügt oft
//    mehrere Orte nacheinander hinzu: ein Push statt fünf). Je Liste höchstens
//    einmal am Tag, je Person höchstens alle 12 Std. ein Listen-Push.
async function listUpdates(now: number) {
  const iso = (m: number) => new Date(now + m * 60000).toISOString();
  // Zuletzt geänderte Listen: letzter neuer Ort vor 20 bis 30 Min. (Cron alle 10 Min.).
  const { data: recent } = await db.from("list_spots").select("list_id, added_at")
    .gte("added_at", iso(-30)).order("added_at", { ascending: false }).limit(500);
  const last = new Map<string, string>();
  for (const r of recent ?? []) if (!last.has(r.list_id)) last.set(r.list_id, r.added_at);
  for (const [listId, at] of last) {
    if (at >= iso(-20)) continue; // es wird noch hinzugefügt
    const { data: l } = await db.from("lists").select("id, title, owner_id, is_public").eq("id", listId).maybeSingle();
    if (!l || !l.is_public) continue;
    const owner = await person(l.owner_id);
    if (!owner || owner.is_demo) continue;
    const { data: fans } = await db.from("list_follows").select("user_id, created_at").eq("list_id", listId).limit(5000);
    for (const f of fans ?? []) {
      const u = f.user_id as string;
      if (u === l.owner_id) continue;
      if (await recently(u, "list_update", 24 * 60, listId)) continue;
      if (await recently(u, "list_update", 12 * 60)) continue;
      if (await blocked(u, l.owner_id)) continue;
      // Nur Orte, die nach dem Speichern und nach dem letzten Push dazukamen.
      const { data: lastPush } = await db.from("push_log").select("sent_at").eq("user_id", u)
        .eq("kind", "list_update").eq("ref", listId).order("sent_at", { ascending: false }).limit(1).maybeSingle();
      const since = [f.created_at as string, lastPush?.sent_at as string | undefined].filter(Boolean).sort().pop()!;
      const { data: fresh } = await db.from("list_spots").select("spot_id, added_at, spots(name, hidden)")
        .eq("list_id", listId).gt("added_at", since).order("added_at", { ascending: false }).limit(50);
      // deno-lint-ignore no-explicit-any
      const visible = (fresh ?? []).filter((x: any) => !x.spots?.hidden);
      if (!visible.length) continue;
      // deno-lint-ignore no-explicit-any
      const names = visible.map((x: any) => (x.spots?.name ?? "").trim()).filter((n: string) => n);
      const n = visible.length;
      const body = names.length
        ? (n === 1 ? `${names[0]} ist neu dabei.` : `${names[0]}${names[1] ? `, ${names[1]}` : ""}${n > 2 ? ` und ${n - 2} weitere` : ""} sind neu dabei.`)
        : (n === 1 ? "Ein neuer Ort ist dazugekommen." : `${n} neue Orte sind dazugekommen.`);
      await sendTo(u, "list_update", {
        title: `Neu in „${l.title}“`,
        body,
        data: { type: "list", id: listId },
      }, listId);
    }
  }
}

// ---------------------------------------------------------------- Fälle
// deno-lint-ignore no-explicit-any
async function handle(type: string, r: any) {
  switch (type) {
    case "meetup_joins": {
      if (r.status !== "going" && r.status !== "requested") return;
      const { data: m } = await db.from("meetups").select("id, host_id, activity, note, kind").eq("id", r.meetup_id).maybeSingle();
      if (!m || m.host_id === r.user_id) return;
      if (await blocked(m.host_id, r.user_id)) return;
      const what = m.activity ?? (m.note ? String(m.note).slice(0, 60) : null);
      // Gesuch: jemand fragt an -> an Ersteller.
      if (r.status === "requested") {
        if (r.old_status === "requested") return;
        const p = await person(r.user_id);
        return sendTo(m.host_id, "gesuch_request", {
          title: `${nameOf(p)} möchte mitmachen`,
          body: what ? `Bei deinem Gesuch: ${what}. Annehmen oder ablehnen?` : "Bei deinem Gesuch. Annehmen oder ablehnen?",
          data: { type: "meetup", id: m.id },
        }, `${m.id}:${r.user_id}`);
      }
      // Ersteller hat angenommen -> an die Person.
      if (r.old_status === "requested") {
        const h = await person(m.host_id);
        return sendTo(r.user_id, "gesuch_accepted", {
          title: "Du bist dabei",
          body: `${nameOf(h)} hat dich angenommen${what ? ` (${what})` : ""}. Im Chat klärt ihr den Rest.`,
          data: { type: "meetup_chat", id: m.id },
        }, m.id);
      }
      if (r.old_status === "going") return;
      const p = await person(r.user_id);
      return sendTo(m.host_id, "meetup_join", {
        title: `${nameOf(p)} kommt mit`,
        body: m.activity ? `Zu deiner Aktivität: ${m.activity}` : (m.note ?? "Zu deiner Aktivität"),
        data: { type: "meetup", id: m.id },
      }, m.id);
    }
    case "direct_messages": {
      if (r.sender_id === r.recipient_id || await blocked(r.sender_id, r.recipient_id)) return;
      // Stummgeschalteter Chat: keine Mitteilung.
      const { data: pref } = await db.from("chat_prefs").select("muted_until")
        .eq("user_id", r.recipient_id).eq("partner_id", r.sender_id).maybeSingle();
      if (pref?.muted_until && new Date(pref.muted_until) > new Date()) return;
      const p = await person(r.sender_id);
      const friends = await follows(r.recipient_id, r.sender_id);
      // Anfragen von Fremden nur einmal pro Stunde und ohne Text.
      if (!friends && await recently(r.recipient_id, "dm_request", 60, r.sender_id)) return;
      return sendTo(r.recipient_id, friends ? "dm" : "dm_request", {
        title: friends ? nameOf(p) : "Neue Nachrichtenanfrage",
        body: friends ? (r.body ? plain(String(r.body)).slice(0, 120) : "📷 Foto") : `${nameOf(p)} möchte dir schreiben`,
        data: { type: "dm", person: r.sender_id },
      }, r.sender_id);
    }
    case "follows": {
      const p = await person(r.follower_id);
      if (!p || p.is_demo) return;
      if (await blocked(r.follower_id, r.followee_id)) return;
      if (await recently(r.followee_id, "follow", 24 * 60, r.follower_id)) return;
      const mutual = await follows(r.followee_id, r.follower_id);
      // Belal 14.12.: "folgt dir" nur in der Glocke, Push nur bei "Ihr seid jetzt Freunde".
      if (!mutual) return;
      return sendTo(r.followee_id, "follow", {
        title: mutual ? `Ihr seid jetzt Freunde` : `${nameOf(p)} folgt dir jetzt`,
        body: mutual ? `Du siehst jetzt, was ${nameOf(p)} vorhat.` : "Folg zurück, dann seid ihr Freunde.",
        data: { type: "person", id: r.follower_id },
      }, r.follower_id);
    }
    case "meetup_messages": {
      const { data: m } = await db.from("meetups").select("id, host_id, activity").eq("id", r.meetup_id).maybeSingle();
      if (!m) return;
      const p = await person(r.user_id);
      for (const u of await participants(m.id, m.host_id)) {
        if (u === r.user_id || await blocked(u, r.user_id)) continue;
        if (await recently(u, "meetup_msg", 10, m.id)) continue; // höchstens alle 10 Min pro Chat
        await sendTo(u, "meetup_msg", {
          title: m.activity ?? "Aktivität",
          body: `${nameOf(p)}: ${String(r.body ?? "").slice(0, 100)}`,
          data: { type: "meetup_chat", id: m.id },
        }, m.id);
      }
      return;
    }
    case "reports": {
      // Neue Meldung: an alle in app_admins (Apple verlangt Prüfung binnen 24 Std).
      const { data: admins } = await db.from("app_admins").select("user_id");
      for (const a of admins ?? []) {
        await sendTo(a.user_id, "report", {
          title: "Neue Meldung",
          body: `${r.target_type ?? "Inhalt"} gemeldet: ${String(r.reason ?? "").slice(0, 80) || "ohne Grund"}`,
          data: { type: "report", id: String(r.id) },
        }, String(r.id));
      }
      return;
    }
    case "moments": {
      const p = await person(r.author_id);
      if (!p || p.is_demo || !r.spot_id) return; // keine Pushes von Demo-Bots
      const { data: spot } = await db.from("spots").select("id, lat, lng").eq("id", r.spot_id).maybeSingle();
      if (!spot?.lat) return;
      // Freunde = folgen sich gegenseitig.
      const { data: f1 } = await db.from("follows").select("follower_id").eq("followee_id", r.author_id);
      const { data: f2 } = await db.from("follows").select("followee_id").eq("follower_id", r.author_id);
      const back = new Set((f2 ?? []).map((x) => x.followee_id));
      const friends = (f1 ?? []).map((x) => x.follower_id).filter((id) => back.has(id));
      if (!friends.length) return;
      const since = new Date(Date.now() - 3 * 3600 * 1000).toISOString();
      const { data: devs } = await db.from("push_devices").select("user_id, last_lat, last_lng")
        .in("user_id", friends).gte("seen_at", since).not("last_lat", "is", null);
      const done = new Set<string>();
      for (const d of devs ?? []) {
        if (done.has(d.user_id)) continue;
        const dist = km(d.last_lat, d.last_lng, spot.lat, spot.lng);
        if (dist > 2) continue;
        if (await recently(d.user_id, "nearby", 24 * 60)) continue; // höchstens 1 pro Tag
        done.add(d.user_id);
        await sendTo(d.user_id, "nearby", {
          title: `${nameOf(p)} hat in deiner Nähe gepostet`,
          body: `${dist < 1 ? `${Math.max(100, Math.round(dist * 10) * 100)} m` : `${dist.toFixed(1).replace(".", ",")} km`} von dir · Moment ansehen`,
          data: { type: "spot", id: spot.id },
        }, spot.id);
      }
      return;
    }
  }
}

Deno.serve(async (req) => {
  const secret = req.headers.get("x-push-secret") ?? "";
  const { data: ok } = await db.rpc("push_hook_ok", { s: secret });
  if (ok !== true) return new Response("forbidden", { status: 403 });
  try {
    const { type, record } = await req.json();
    if (type === "selftest") {
      // Prüft Schlüssel + Anmeldung bei Apple mit einem Schein-Token:
      // 400 BadDeviceToken = Schlüssel ok, 403 = Schlüssel falsch.
      const jwt = await apnsJwt();
      if (!jwt) return Response.json({ ok: false, reason: "no key" });
      const res = await fetch(`https://api.push.apple.com/3/device/${"0".repeat(64)}`, {
        method: "POST",
        headers: { authorization: `bearer ${jwt}`, "apns-topic": TOPIC, "apns-push-type": "alert", "content-type": "application/json" },
        body: JSON.stringify({ aps: { alert: "test" } }),
      });
      const text = await res.text();
      console.log("selftest", res.status, text);
      return Response.json({ status: res.status, body: text });
    }
    if (type === "cron") {
      await cron();
      try {
        await listUpdates(Date.now());
      } catch (e) {
        console.error("push-dispatch listUpdates", e);
      }
      try {
        await wantNearby(Date.now());
      } catch (e) {
        console.error("push-dispatch wantNearby", e);
      }
      return Response.json({ ok: true });
    }
    await handle(type, record);
    return Response.json({ ok: true });
  } catch (e) {
    console.error("push-dispatch", e);
    return Response.json({ ok: false }, { status: 500 });
  }
});
