// Admin-API für das Web-Dashboard (admin/ im Repo, eigenes Netlify-Projekt).
// Jeder Aufruf: Login-Token prüfen -> Nutzer muss in public.app_admins stehen.
// Erst dann arbeitet die Funktion mit der Service-Rolle. Der Browser sieht nie einen geheimen Schlüssel.
// Jede ändernde Aktion landet in public.admin_log.
// Body: {"action": "...", ...}
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { ROSTER, byKey, createActivity, teamRows } from "../_shared/team.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, status = 200) => Response.json(b, { status, headers: cors });
class Bad extends Error {}

const DAY = 86400000;
const TZ = "Europe/Berlin";
const dayKey = (iso: string) => new Date(iso).toLocaleDateString("sv-SE", { timeZone: TZ });

// Was im Dashboard bearbeitet/angelegt werden darf (Tabelle -> erlaubte Spalten).
const EDIT: Record<string, string[]> = {
  groups: ["name", "about", "cover_url", "city", "is_public", "category", "women_only", "owner_id"],
  lists: ["title", "description", "emoji", "is_public", "cover_url", "expires_at", "owner_id"],
  events: ["title", "description", "starts_at", "ends_at", "capacity", "is_public", "spot_id", "group_id",
    "ticket_url", "image_url", "category", "price_text", "hours", "host_id"],
  meetups: ["activity", "note", "starts_at", "spot_id", "group_id", "event_id", "area_lat", "area_lng",
    "spots_needed", "image_url", "kind", "join_mode", "host_id", "expires_at"],
  profiles: ["display_name", "bio", "avatar_url", "username", "is_creator", "figure"],
};
// Inhalte, die gemeldet/ausgeblendet/gelöscht werden können -> Tabelle, Autor-Spalte, Text-Spalte.
const CONTENT: Record<string, { table: string; author: string; text: string }> = {
  moment: { table: "moments", author: "author_id", text: "caption" },
  group_message: { table: "group_messages", author: "user_id", text: "body" },
  meetup_message: { table: "meetup_messages", author: "user_id", text: "body" },
  direct_message: { table: "direct_messages", author: "sender_id", text: "body" },
  meetup: { table: "meetups", author: "host_id", text: "activity" },
  event: { table: "events", author: "host_id", text: "title" },
  group: { table: "groups", author: "owner_id", text: "name" },
  list: { table: "lists", author: "owner_id", text: "title" },
  question: { table: "spot_questions", author: "user_id", text: "body" },
  answer: { table: "spot_answers", author: "user_id", text: "body" },
  profile: { table: "profiles", author: "id", text: "display_name" },
};
const LISTS: Record<string, { select: string; order: string; search?: string[] }> = {
  groups: { select: "id,name,about,cover_url,city,is_public,category,women_only,owner_id,created_at", order: "created_at", search: ["name"] },
  lists: { select: "id,title,description,emoji,is_public,cover_url,expires_at,owner_id,created_at,updated_at", order: "updated_at", search: ["title"] },
  events: { select: "id,title,description,starts_at,ends_at,capacity,is_public,spot_id,group_id,source,ticket_url,image_url,category,price_text,host_id,created_at", order: "starts_at", search: ["title"] },
  meetups: { select: "id,activity,note,starts_at,expires_at,spot_id,group_id,event_id,spots_needed,image_url,kind,join_mode,host_id,created_at", order: "created_at", search: ["activity", "note"] },
};

function pick(table: string, v: Record<string, unknown>) {
  const out: Record<string, unknown> = {};
  for (const k of EDIT[table] ?? []) if (k in v) out[k] = v[k] === "" ? null : v[k];
  return out;
}

async function all<T>(q: () => any, max = 20000): Promise<T[]> {
  const out: T[] = [];
  for (let from = 0; from < max; from += 1000) {
    const { data, error } = await q().range(from, from + 999);
    if (error) throw new Error(error.message);
    out.push(...(data ?? []));
    if (!data || data.length < 1000) break;
  }
  return out;
}

async function count(db: SupabaseClient, table: string, f?: (q: any) => any) {
  let q = db.from(table).select("*", { count: "exact", head: true });
  if (f) q = f(q);
  const { count: n, error } = await q;
  if (error) throw new Error(`${table}: ${error.message}`);
  return n ?? 0;
}

async function daleId(db: SupabaseClient) {
  const { data } = await db.from("profiles").select("id").eq("username", "dale").maybeSingle();
  return data?.id as string | undefined;
}

async function profilesById(db: SupabaseClient, ids: (string | null | undefined)[]) {
  const uniq = [...new Set(ids.filter(Boolean))] as string[];
  if (!uniq.length) return {};
  const { data } = await db.from("profiles").select("id,username,display_name,avatar_url,is_demo,is_creator").in("id", uniq);
  return Object.fromEntries((data ?? []).map((p) => [p.id, p]));
}

// ---------- Kennzahlen ----------
async function stats(db: SupabaseClient) {
  const now = Date.now();
  const since30 = new Date(now - 30 * DAY).toISOString();
  const profiles = await all<{ id: string; is_demo: boolean; created_at: string }>(
    () => db.from("profiles").select("id,is_demo,created_at"));
  const demo = new Set(profiles.filter((p) => p.is_demo).map((p) => p.id));
  const real = profiles.filter((p) => !p.is_demo);

  // Wer hat in 30 Tagen etwas getan (posten, zusagen, schreiben, einchecken, Aktivität starten)?
  const acts: { u: string; t: string; k: string }[] = [];
  const grab = async (table: string, uCol: string, tCol: string, k: string) => {
    const rows = await all<Record<string, string>>(() => db.from(table).select(`${uCol},${tCol}`).gte(tCol, since30));
    for (const r of rows) if (r[uCol]) acts.push({ u: r[uCol], t: r[tCol], k });
  };
  await Promise.all([
    grab("moments", "author_id", "created_at", "moments"),
    grab("meetups", "host_id", "created_at", "meetups"),
    grab("meetup_joins", "user_id", "created_at", "joins"),
    grab("group_messages", "user_id", "created_at", "messages"),
    grab("meetup_messages", "user_id", "created_at", "messages"),
    grab("direct_messages", "sender_id", "created_at", "messages"),
    grab("spot_visits", "user_id", "checked_in_at", "checkins"),
    grab("lists", "owner_id", "created_at", "lists"),
  ]);
  const realActs = acts.filter((a) => !demo.has(a.u));

  // Letzte Anmeldung aus Auth (zählt als "geöffnet", bis PostHog genauer ist).
  const signIns: string[] = [];
  for (let page = 1; page < 50; page++) {
    const { data, error } = await db.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) break;
    for (const u of data.users) if (!demo.has(u.id) && u.last_sign_in_at) signIns.push(u.last_sign_in_at);
    if (data.users.length < 1000) break;
  }

  const activeIn = (ms: number) => new Set(realActs.filter((a) => now - Date.parse(a.t) < ms).map((a) => a.u)).size;

  // Tageskurven (30 Tage, deutsche Zeit)
  const days: string[] = [];
  for (let i = 29; i >= 0; i--) days.push(dayKey(new Date(now - i * DAY).toISOString()));
  const series: Record<string, number[]> = { signups: [], active: [], moments: [], meetups: [], joins: [], messages: [] };
  const idx = Object.fromEntries(days.map((d, i) => [d, i]));
  for (const k of Object.keys(series)) series[k] = days.map(() => 0);
  for (const p of real) { const i = idx[dayKey(p.created_at)]; if (i !== undefined) series.signups[i]++; }
  const activeSets = days.map(() => new Set<string>());
  for (const a of realActs) {
    const i = idx[dayKey(a.t)];
    if (i === undefined) continue;
    activeSets[i].add(a.u);
    if (a.k in series) series[a.k][i]++;
  }
  series.active = activeSets.map((s) => s.size);

  const nowIso = new Date().toISOString();
  const [groups, lists, daleLists, liveMeetups, events, upcomingEvents, openReports, feedback, inboxNew, momentsLive, oldestOpen] = await Promise.all([
    count(db, "groups"),
    count(db, "lists"),
    (async () => { const id = await daleId(db); return id ? count(db, "lists", (q) => q.eq("owner_id", id)) : 0; })(),
    count(db, "meetups", (q) => q.gt("expires_at", nowIso)),
    count(db, "events"),
    count(db, "events", (q) => q.gt("starts_at", nowIso)),
    count(db, "reports", (q) => q.eq("status", "open")),
    count(db, "feedback"),
    count(db, "support_inbox", (q) => q.eq("status", "neu")),
    count(db, "moments", (q) => q.gt("expires_at", nowIso)),
    db.from("reports").select("created_at").eq("status", "open").order("created_at").limit(1).maybeSingle(),
  ]);

  // Trichter: angemeldet -> Profil fertig (Nutzername) -> erste Zusage/Aktivität -> wiedergekommen (aktiv an 2+ Tagen)
  const doers = new Map<string, Set<string>>();
  for (const a of realActs) {
    if (!doers.has(a.u)) doers.set(a.u, new Set());
    doers.get(a.u)!.add(dayKey(a.t));
  }
  const allActs = await Promise.all([
    count(db, "meetup_joins"), count(db, "meetups"), count(db, "moments"),
  ]);

  return {
    generated_at: nowIso,
    users: {
      total: real.length,
      bots: demo.size,
      new_1d: real.filter((p) => now - Date.parse(p.created_at) < DAY).length,
      new_7d: real.filter((p) => now - Date.parse(p.created_at) < 7 * DAY).length,
      active_1d: activeIn(DAY),
      active_7d: activeIn(7 * DAY),
      active_30d: activeIn(30 * DAY),
      opened_1d: signIns.filter((t) => now - Date.parse(t) < DAY).length,
      opened_7d: signIns.filter((t) => now - Date.parse(t) < 7 * DAY).length,
    },
    content: {
      moments_live: momentsLive,
      moments_7d: realActs.filter((a) => a.k === "moments" && now - Date.parse(a.t) < 7 * DAY).length,
      meetups_live: liveMeetups,
      meetups_7d: realActs.filter((a) => a.k === "meetups" && now - Date.parse(a.t) < 7 * DAY).length,
      joins_7d: realActs.filter((a) => a.k === "joins" && now - Date.parse(a.t) < 7 * DAY).length,
      messages_7d: realActs.filter((a) => a.k === "messages" && now - Date.parse(a.t) < 7 * DAY).length,
      groups, lists, dale_lists: daleLists, events, upcoming_events: upcomingEvents,
      totals: { joins: allActs[0], meetups: allActs[1], moments: allActs[2] },
    },
    moderation: {
      open_reports: openReports,
      oldest_open: (oldestOpen as any)?.data?.created_at ?? null,
      feedback,
      inbox_new: inboxNew,
    },
    funnel: {
      signed_up: real.length,
      did_something: [...doers.keys()].length,
      came_back: [...doers.values()].filter((s) => s.size >= 2).length,
    },
    days,
    series,
  };
}

// ---------- Moderation ----------
async function preview(db: SupabaseClient, type: string, id: string) {
  const c = CONTENT[type];
  if (!c) return null;
  const { data } = await db.from(c.table).select("*").eq("id", id).maybeSingle();
  if (!data) return { missing: true };
  const row = data as Record<string, any>;
  let media: string | null = null;
  if (type === "moment" && row.media_path) {
    const { data: s } = await db.storage.from("moments").createSignedUrl(row.media_path, 3600);
    media = s?.signedUrl ?? null;
  } else if (row.image_path) {
    const { data: s } = await db.storage.from("chat").createSignedUrl(row.image_path, 3600);
    media = s?.signedUrl ?? null;
  } else {
    media = row.image_url ?? row.cover_url ?? row.avatar_url ?? null;
  }
  return { text: row[c.text] ?? null, author_id: row[c.author] ?? null, created_at: row.created_at ?? null, media, media_type: row.media_type ?? null, row };
}

async function moderation(db: SupabaseClient) {
  const { data: queue, error } = await db.from("moderation_queue").select("*");
  if (error) throw new Error(error.message);
  const { data: hidden } = await db.from("admin_hidden").select("*").order("created_at", { ascending: false }).limit(200);
  const items = await Promise.all((queue ?? []).map(async (q: any) => {
    const [p, reports] = await Promise.all([
      preview(db, q.target_type, q.target_id),
      db.from("reports").select("id,reporter_id,reason,created_at").eq("target_type", q.target_type).eq("target_id", q.target_id).eq("status", "open").order("created_at"),
    ]);
    const adminHidden = (hidden ?? []).some((h: any) => h.target_type === q.target_type && h.target_id === q.target_id);
    return { ...q, admin_hidden: adminHidden, preview: p, reports: reports.data ?? [] };
  }));
  const people = await profilesById(db, items.flatMap((i: any) => [i.preview?.author_id, ...i.reports.map((r: any) => r.reporter_id)]));
  return { items, hidden: hidden ?? [], people };
}

async function deleteContent(db: SupabaseClient, type: string, id: string) {
  const c = CONTENT[type];
  if (!c) throw new Bad("Unbekannter Inhalt");
  if (type === "profile") return deleteUser(db, id);
  const { data } = await db.from(c.table).select("*").eq("id", id).maybeSingle();
  const row = data as Record<string, any> | null;
  if (type === "moment" && row?.media_path) await db.storage.from("moments").remove([row.media_path]);
  if (row?.image_path) await db.storage.from("chat").remove([row.image_path]);
  const { error } = await db.from(c.table).delete().eq("id", id);
  if (error) throw new Error(error.message);
  await db.from("admin_hidden").delete().eq("target_type", type).eq("target_id", id);
  await db.from("reports").update({ status: "done" }).eq("target_type", type).eq("target_id", id).eq("status", "open");
  return { deleted: true, snapshot: row };
}

async function deleteUser(db: SupabaseClient, uid: string) {
  const { data: isAdmin } = await db.from("app_admins").select("user_id").eq("user_id", uid).maybeSingle();
  if (isAdmin) throw new Bad("Admins können hier nicht gelöscht werden.");
  const wipe = async (bucket: string, dir: string) => {
    const { data: items } = await db.storage.from(bucket).list(dir, { limit: 1000 });
    const files: string[] = [];
    for (const it of items ?? []) {
      const path = `${dir}/${it.name}`;
      if (it.id === null) await wipe(bucket, path);
      else files.push(path);
    }
    if (files.length) await db.storage.from(bucket).remove(files);
  };
  for (const b of ["moments", "avatars", "media", "chat"]) {
    try { await wipe(b, uid); } catch (e) { console.error("wipe", b, e); }
  }
  const { error } = await db.auth.admin.deleteUser(uid);
  if (error) throw new Error(error.message);
  return { deleted: true };
}

// ---------- Nutzer ----------
async function users(db: SupabaseClient, b: any) {
  const q = String(b.q ?? "").trim().toLowerCase();
  const filter = String(b.filter ?? "real");
  let query = db.from("profiles").select("id,username,display_name,avatar_url,is_demo,is_creator,created_at").order("created_at", { ascending: false }).limit(200);
  if (filter === "real") query = query.eq("is_demo", false);
  if (filter === "bots") query = query.eq("is_demo", true);
  if (q) query = query.or(`username.ilike.%${q.replace(/[%,()]/g, "")}%,display_name.ilike.%${q.replace(/[%,()]/g, "")}%`);
  const { data, error } = await query;
  if (error) throw new Error(error.message);
  const ids = (data ?? []).map((p) => p.id);
  const authInfo: Record<string, any> = {};
  for (let page = 1; page < 50; page++) {
    const { data: a, error: e } = await db.auth.admin.listUsers({ page, perPage: 1000 });
    if (e) break;
    for (const u of a.users) if (ids.includes(u.id)) authInfo[u.id] = { last_sign_in_at: u.last_sign_in_at, banned_until: (u as any).banned_until ?? null, provider: u.app_metadata?.provider ?? null };
    if (a.users.length < 1000) break;
  }
  return { users: (data ?? []).map((p) => ({ ...p, ...authInfo[p.id] })) };
}

async function userDetail(db: SupabaseClient, id: string) {
  const [{ data: profile }, { data: auth }, priv, reportsAbout, reportsBy, moments, meetups, joins, groups, lists, admin] = await Promise.all([
    db.from("profiles").select("*").eq("id", id).maybeSingle(),
    db.auth.admin.getUserById(id),
    db.from("user_private").select("birthdate,gender,created_at").eq("user_id", id).maybeSingle(),
    db.from("reports").select("id,target_type,target_id,reason,status,created_at,reporter_id").eq("target_type", "profile").eq("target_id", id).order("created_at", { ascending: false }),
    db.from("reports").select("id,target_type,target_id,reason,status,created_at").eq("reporter_id", id).order("created_at", { ascending: false }).limit(50),
    db.from("moments").select("id,caption,created_at,expires_at,spot_id").eq("author_id", id).order("created_at", { ascending: false }).limit(30),
    db.from("meetups").select("id,activity,note,starts_at,created_at,expires_at").eq("host_id", id).order("created_at", { ascending: false }).limit(30),
    count(db, "meetup_joins", (q) => q.eq("user_id", id)),
    db.from("group_members").select("role,joined_at,groups(id,name)").eq("user_id", id),
    db.from("lists").select("id,title,is_public,created_at").eq("owner_id", id).order("created_at", { ascending: false }),
    db.from("app_admins").select("user_id").eq("user_id", id).maybeSingle(),
  ]);
  if (!profile) throw new Bad("Nutzer nicht gefunden");
  const u = auth?.user;
  return {
    profile,
    account: u ? {
      email: u.email ?? null, provider: u.app_metadata?.provider ?? null, providers: u.app_metadata?.providers ?? [],
      created_at: u.created_at, last_sign_in_at: u.last_sign_in_at, banned_until: (u as any).banned_until ?? null,
    } : null,
    private: priv.data ?? null,
    is_admin: !!admin.data,
    reports_about: reportsAbout.data ?? [],
    reports_by: reportsBy.data ?? [],
    moments: moments.data ?? [],
    meetups: meetups.data ?? [],
    joins,
    groups: groups.data ?? [],
    lists: lists.data ?? [],
  };
}

// ---------- Inhalte (Gruppen, Listen, Events, Aktivitäten) ----------
async function listEntity(db: SupabaseClient, table: string, b: any) {
  const cfg = LISTS[table];
  if (!cfg) throw new Bad("Unbekannte Tabelle");
  let q = db.from(table).select(cfg.select).order(cfg.order, { ascending: false }).limit(Math.min(500, Number(b.limit) || 300));
  const s = String(b.q ?? "").trim().replace(/[%,()]/g, "");
  if (s && cfg.search) q = q.or(cfg.search.map((c) => `${c}.ilike.%${s}%`).join(","));
  if (b.owner === "dale") {
    const id = await daleId(db);
    const col = table === "groups" || table === "lists" ? "owner_id" : "host_id";
    if (id) q = q.eq(col, id);
  }
  if (table === "events" && b.upcoming) q = q.gt("starts_at", new Date(Date.now() - 6 * 3600000).toISOString());
  if (table === "meetups" && b.live) q = q.gt("expires_at", new Date().toISOString());
  const { data, error } = await q;
  if (error) throw new Error(error.message);
  const rows = (data ?? []) as Record<string, any>[];
  const people = await profilesById(db, rows.map((r) => r.owner_id ?? r.host_id));
  // Zähler
  if (table === "groups" && rows.length) {
    const m = await all<{ group_id: string }>(() => db.from("group_members").select("group_id").in("group_id", rows.map((r) => r.id)));
    const c: Record<string, number> = {};
    for (const r of m) c[r.group_id] = (c[r.group_id] ?? 0) + 1;
    rows.forEach((r) => (r.members = c[r.id] ?? 0));
  }
  if (table === "lists" && rows.length) {
    const m = await all<{ list_id: string }>(() => db.from("list_spots").select("list_id").in("list_id", rows.map((r) => r.id)));
    const c: Record<string, number> = {};
    for (const r of m) c[r.list_id] = (c[r.list_id] ?? 0) + 1;
    rows.forEach((r) => (r.spots = c[r.id] ?? 0));
  }
  if (table === "meetups" && rows.length) {
    const m = await all<{ meetup_id: string; status: string }>(() => db.from("meetup_joins").select("meetup_id,status").in("meetup_id", rows.map((r) => r.id)));
    const c: Record<string, number> = {};
    for (const r of m) if (r.status === "going") c[r.meetup_id] = (c[r.meetup_id] ?? 0) + 1;
    rows.forEach((r) => (r.going = c[r.id] ?? 0));
  }
  return { rows, people, dale_id: await daleId(db) };
}

async function getEntity(db: SupabaseClient, table: string, id: string) {
  if (!LISTS[table]) throw new Bad("Unbekannte Tabelle");
  const { data, error } = await db.from(table).select("*").eq("id", id).maybeSingle();
  if (error) throw new Error(error.message);
  if (!data) throw new Bad("Nicht gefunden");
  const extra: Record<string, unknown> = {};
  if (table === "lists") {
    const { data: s } = await db.from("list_spots").select("spot_id,position,note,added_at,spots(id,google_place_id,category,lat,lng)").eq("list_id", id).order("position");
    extra.spots = s ?? [];
  }
  if (table === "groups") {
    const { data: m } = await db.from("group_members").select("user_id,role,joined_at").eq("group_id", id).order("joined_at").limit(500);
    extra.members = m ?? [];
    extra.people = await profilesById(db, (m ?? []).map((x) => x.user_id));
  }
  if (table === "meetups") {
    const { data: j } = await db.from("meetup_joins").select("user_id,status,created_at").eq("meetup_id", id);
    extra.joins = j ?? [];
    extra.people = await profilesById(db, (j ?? []).map((x) => x.user_id));
  }
  return { row: data, ...extra };
}

async function saveEntity(db: SupabaseClient, table: string, id: string | null, values: Record<string, unknown>) {
  if (!EDIT[table]) throw new Bad("Unbekannte Tabelle");
  const v = pick(table, values);
  if (table !== "profiles" && !id) {
    const dale = await daleId(db);
    if (table === "groups" || table === "lists") v.owner_id ??= dale;
    if (table === "events") { v.host_id ??= dale; (v as any).source = "dale"; (v as any).external_id = `dale-${crypto.randomUUID()}`; }
    if (table === "meetups") v.host_id ??= dale;
  }
  if (table === "lists" && id) (v as any).updated_at = new Date().toISOString();
  const q = id ? db.from(table).update(v).eq("id", id) : db.from(table).insert(v);
  const { data, error } = await q.select("*").single();
  if (error) throw new Bad(error.message);
  return { row: data };
}

async function listSpots(db: SupabaseClient, b: any) {
  const listId = String(b.list_id ?? "");
  if (b.op === "add") {
    const { data: max } = await db.from("list_spots").select("position").eq("list_id", listId).order("position", { ascending: false }).limit(1).maybeSingle();
    const { error } = await db.from("list_spots").insert({ list_id: listId, spot_id: b.spot_id, note: b.note ?? null, position: (max?.position ?? -1) + 1 });
    if (error) throw new Bad(error.message);
  } else if (b.op === "remove") {
    const { error } = await db.from("list_spots").delete().eq("list_id", listId).eq("spot_id", b.spot_id);
    if (error) throw new Bad(error.message);
  } else if (b.op === "note") {
    const { error } = await db.from("list_spots").update({ note: b.note || null }).eq("list_id", listId).eq("spot_id", b.spot_id);
    if (error) throw new Bad(error.message);
  } else if (b.op === "order") {
    const ids: string[] = Array.isArray(b.spot_ids) ? b.spot_ids : [];
    for (let i = 0; i < ids.length; i++) await db.from("list_spots").update({ position: i }).eq("list_id", listId).eq("spot_id", ids[i]);
  } else throw new Bad("Unbekannte Listen-Aktion");
  await db.from("lists").update({ updated_at: new Date().toISOString() }).eq("id", listId);
  return { ok: true };
}

// ---------- PostHog (optional, sobald POSTHOG_PERSONAL_API_KEY gesetzt ist) ----------
async function posthog(b: any) {
  const key = Deno.env.get("POSTHOG_PERSONAL_API_KEY");
  const project = Deno.env.get("POSTHOG_PROJECT_ID") ?? "329628";
  const host = Deno.env.get("POSTHOG_HOST") ?? "https://eu.posthog.com";
  if (!key) return { configured: false };
  const queries: Record<string, string> = {
    dau: "select toDate(timestamp) as d, count(distinct person_id) from events where timestamp > now() - interval 30 day group by d order by d",
    top_events: "select event, count() as n from events where timestamp > now() - interval 7 day group by event order by n desc limit 25",
    screens: "select properties.screen as s, count() as n from events where event = 'screen_viewed' and timestamp > now() - interval 7 day group by s order by n desc limit 15",
    errors: "select toDate(timestamp) as d, count() from events where event = '$exception' and timestamp > now() - interval 30 day group by d order by d",
  };
  const out: Record<string, unknown> = { configured: true };
  for (const [name, hogql] of Object.entries(queries)) {
    if (b.only && b.only !== name) continue;
    const r = await fetch(`${host}/api/projects/${project}/query/`, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({ query: { kind: "HogQLQuery", query: hogql } }),
    });
    out[name] = r.ok ? (await r.json()).results : { error: r.status };
  }
  return out;
}

// ---------- Redaktionsteam (Seite "Redaktion") ----------
async function team(db: SupabaseClient) {
  const rows = await teamRows(db);
  const ids = rows.map((r) => r.user_id);
  const { data: st } = await db.from("team_settings").select("paused").eq("id", 1).maybeSingle();
  const now = new Date().toISOString();
  const since = new Date(Date.now() - 30 * DAY).toISOString();
  const meetups = ids.length ? await all<any>(() => db.from("meetups").select("id,host_id,starts_at,created_at").in("host_id", ids).gte("created_at", since)) : [];
  const msgs = ids.length ? await all<any>(() => db.from("group_messages").select("user_id,created_at").in("user_id", ids).gte("created_at", since)) : [];
  const people = await profilesById(db, ids);
  const members = rows.map((r) => {
    const m = byKey(r.key);
    const mine = meetups.filter((x) => x.host_id === r.user_id);
    const last = [...mine.map((x) => x.created_at), ...msgs.filter((x) => x.user_id === r.user_id).map((x) => x.created_at)].sort().pop() ?? null;
    return { ...r, focus: m?.focus ?? r.key, group: m?.group ?? null, activity: m?.activity ?? null,
      upcoming: mine.filter((x) => x.starts_at > now).length, made30: mine.length,
      msgs30: msgs.filter((x) => x.user_id === r.user_id).length, last_post_at: last };
  }).sort((a, b) => ROSTER.findIndex((x) => x.key === a.key) - ROSTER.findIndex((x) => x.key === b.key));
  const { data: groups } = await db.from("groups").select("id,name").eq("owner_id", (await daleId(db)) ?? "").order("name");
  return { paused: !!st?.paused, members, people, groups: groups ?? [] };
}

async function teamFeed(db: SupabaseClient, userId?: string) {
  const ids = userId ? [userId] : (await teamRows(db)).map((r) => r.user_id);
  if (!ids.length) return { items: [], people: {} };
  const [mu, gm, li] = await Promise.all([
    db.from("meetups").select("id,host_id,activity,note,starts_at,created_at,spot:spots(name),group_id,joins:meetup_joins(user_id)").in("host_id", ids).order("created_at", { ascending: false }).limit(60),
    db.from("group_messages").select("id,user_id,body,created_at,group:groups(name)").in("user_id", ids).order("created_at", { ascending: false }).limit(60),
    db.from("lists").select("id,owner_id,title,updated_at").in("owner_id", ids).order("updated_at", { ascending: false }).limit(30),
  ]);
  const items = [
    ...(mu.data ?? []).map((x: any) => ({ type: "meetup", id: x.id, who: x.host_id, at: x.created_at, text: x.note ?? x.activity,
      sub: `${x.spot?.name ?? "ohne Ort"} · ${x.starts_at ?? ""}`, starts_at: x.starts_at, joins: (x.joins ?? []).length })),
    ...(gm.data ?? []).map((x: any) => ({ type: "group_message", id: x.id, who: x.user_id, at: x.created_at, text: x.body, sub: x.group?.name ?? "" })),
    ...(li.data ?? []).map((x: any) => ({ type: "list", id: x.id, who: x.owner_id, at: x.updated_at, text: x.title, sub: "Liste" })),
  ].sort((a, b) => (a.at < b.at ? 1 : -1)).slice(0, 120);
  return { items, people: await profilesById(db, ids) };
}

// ---------- Postfach (support_inbox, eingehend über Resend) ----------
const MAIL_FROM = Deno.env.get("MAIL_FROM") ?? "dale <hallo@daleapp.de>";
const mailAddr = (s: string) => (s.match(/<([^>]+)>/)?.[1] ?? s).trim();
const escHtml = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));

async function inbox(db: SupabaseClient, b: any) {
  const status = ["neu", "erledigt", "spam"].includes(b.status) ? b.status : "neu";
  const { data, error } = await db.from("support_inbox")
    .select("id,from_addr,to_addrs,cc_addrs,subject,body_text,body_html,attachments,received_at,status,handled_by,handled_at,note")
    .eq("status", status).order("received_at", { ascending: false }).limit(200);
  if (error) throw error;
  const ids = (data ?? []).map((m) => m.id);
  const { data: replies } = ids.length
    ? await db.from("admin_log").select("admin_id,target_id,detail,created_at").eq("action", "mail_reply").in("target_id", ids).order("created_at")
    : { data: [] as any[] };
  const counts: Record<string, number> = {};
  for (const s of ["neu", "erledigt", "spam"]) counts[s] = await count(db, "support_inbox", (q) => q.eq("status", s));
  return {
    rows: data ?? [], replies: replies ?? [], counts,
    people: await profilesById(db, [...(data ?? []).map((m) => m.handled_by), ...(replies ?? []).map((r) => r.admin_id)]),
  };
}

async function inboxReply(db: SupabaseClient, me: string, id: string, text: string) {
  const key = Deno.env.get("RESEND_API_KEY");
  if (!key) throw new Bad("RESEND_API_KEY fehlt in Supabase");
  if (!text.trim()) throw new Bad("Antwort ist leer");
  if (text.length > 20000) throw new Bad("Antwort ist zu lang");
  const { data: m } = await db.from("support_inbox").select("id,from_addr,subject,message_id,body_text,received_at").eq("id", id).maybeSingle();
  if (!m) throw new Bad("Mail nicht gefunden");
  const to = mailAddr(m.from_addr);
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(to)) throw new Bad("Absender-Adresse ungültig");
  if (to.toLowerCase().endsWith("@daleapp.de")) throw new Bad("Antwort an eine eigene Adresse ist gesperrt (Schleife)");
  const subject = /^(re|aw):/i.test(m.subject ?? "") ? m.subject! : `Re: ${m.subject ?? "deine Nachricht"}`;
  const quoted = (m.body_text ?? "").split("\n").slice(0, 60).map((l: string) => `> ${l}`).join("\n");
  const plain = `${text.trim()}\n\n${quoted ? `Am ${new Date(m.received_at).toLocaleString("de-DE", { timeZone: TZ })} schrieb ${m.from_addr}:\n${quoted}` : ""}`.trim();
  const html = `<div style="font-family:sans-serif;white-space:pre-wrap">${escHtml(text.trim())}</div>`;
  const headers: Record<string, string> = {};
  if (m.message_id) { headers["In-Reply-To"] = m.message_id; headers["References"] = m.message_id; }
  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from: MAIL_FROM, to: [to], subject, text: plain, html, headers }),
  });
  const out = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`Resend ${r.status}: ${out?.message ?? "Fehler"}`);
  await db.from("support_inbox").update({ status: "erledigt", handled_by: me, handled_at: new Date().toISOString() }).eq("id", id);
  return { to, subject, resend_id: out?.id ?? null };
}

// ---------- Einstieg ----------
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: who } = await db.auth.getUser(token);
  const me = who?.user?.id;
  if (!me) return json({ error: "Nicht angemeldet" }, 401);
  const { data: isAdmin } = await db.from("app_admins").select("user_id").eq("user_id", me).maybeSingle();
  if (!isAdmin) return json({ error: "Kein Admin-Zugang" }, 403);

  let b: any = {};
  try { b = await req.json(); } catch { /* leer */ }
  const action = String(b.action ?? "");
  const log = (what: string, type?: string, id?: string, detail?: unknown) =>
    db.from("admin_log").insert({ admin_id: me, action: what, target_type: type ?? null, target_id: id ?? null, detail: detail ?? null });

  try {
    switch (action) {
      case "me": {
        const { data } = await db.from("profiles").select("id,username,display_name,avatar_url").eq("id", me).maybeSingle();
        return json({ me: data, email: who.user?.email ?? null });
      }
      case "stats": return json(await stats(db));
      case "posthog": return json(await posthog(b));
      case "moderation": return json(await moderation(db));
      case "preview": return json(await preview(db, String(b.type), String(b.id)));
      case "hide": {
        if (!CONTENT[b.type]) throw new Bad("Unbekannter Inhalt");
        const { error } = await db.from("admin_hidden").upsert({ target_type: b.type, target_id: b.id, hidden_by: me, reason: b.reason ?? null });
        if (error) throw new Error(error.message);
        await log("hide", b.type, b.id, { reason: b.reason ?? null });
        return json({ ok: true });
      }
      case "unhide": {
        await db.from("admin_hidden").delete().eq("target_type", b.type).eq("target_id", b.id);
        await log("unhide", b.type, b.id);
        return json({ ok: true });
      }
      case "resolve": {
        // Alle offenen Meldungen zu einem Inhalt erledigen (z. B. "kein Verstoß").
        const { error } = await db.from("reports").update({ status: "done" }).eq("target_type", b.type).eq("target_id", b.id).eq("status", "open");
        if (error) throw new Error(error.message);
        await log("resolve", b.type, b.id, { note: b.note ?? null });
        return json({ ok: true });
      }
      case "delete": {
        const r = await deleteContent(db, String(b.type), String(b.id));
        await log("delete", b.type, b.id, { snapshot: (r as any).snapshot ?? null, reason: b.reason ?? null });
        return json({ ok: true });
      }
      case "users": return json(await users(db, b));
      case "user": return json(await userDetail(db, String(b.id)));
      case "ban": {
        // Sperre über Supabase Auth: Anmeldung und Token-Erneuerung schlagen fehl.
        const hours = Math.max(1, Math.min(876000, Number(b.hours) || 876000));
        const { data: adm } = await db.from("app_admins").select("user_id").eq("user_id", b.id).maybeSingle();
        if (adm) throw new Bad("Admins können nicht gesperrt werden.");
        const { error } = await db.auth.admin.updateUserById(b.id, { ban_duration: `${hours}h` } as any);
        if (error) throw new Error(error.message);
        await log("ban", "profile", b.id, { hours, reason: b.reason ?? null });
        return json({ ok: true });
      }
      case "unban": {
        const { error } = await db.auth.admin.updateUserById(b.id, { ban_duration: "none" } as any);
        if (error) throw new Error(error.message);
        await log("unban", "profile", b.id);
        return json({ ok: true });
      }
      case "delete_user": {
        await deleteUser(db, String(b.id));
        await log("delete_user", "profile", b.id, { reason: b.reason ?? null });
        return json({ ok: true });
      }
      case "list": return json(await listEntity(db, String(b.table), b));
      case "get": return json(await getEntity(db, String(b.table), String(b.id)));
      case "save": {
        const r = await saveEntity(db, String(b.table), b.id ? String(b.id) : null, b.values ?? {});
        await log(b.id ? "update" : "create", b.table, (r.row as any).id, { values: pick(String(b.table), b.values ?? {}) });
        return json(r);
      }
      case "list_spots": {
        const r = await listSpots(db, b);
        await log(`list_spots_${b.op}`, "list", b.list_id, { spot_id: b.spot_id ?? null });
        return json(r);
      }
      case "group_member": {
        if (b.op === "remove") await db.from("group_members").delete().eq("group_id", b.group_id).eq("user_id", b.user_id);
        else if (b.op === "role") await db.from("group_members").update({ role: b.role === "host" ? "host" : "member" }).eq("group_id", b.group_id).eq("user_id", b.user_id);
        else throw new Bad("Unbekannte Aktion");
        await log(`group_member_${b.op}`, "group", b.group_id, { user_id: b.user_id, role: b.role ?? null });
        return json({ ok: true });
      }
      case "feedback": {
        const { data } = await db.from("feedback").select("*").order("created_at", { ascending: false }).limit(300);
        return json({ rows: data ?? [], people: await profilesById(db, (data ?? []).map((f) => f.user_id)) });
      }
      case "inbox": return json(await inbox(db, b));
      // Warteliste für Städte ohne dale (Belal 15.12.: Start nur in München).
      case "waitlist": {
        const [cities, rows, regions] = await Promise.all([
          db.from("waitlist_cities").select("*").order("total", { ascending: false }).limit(200),
          db.from("waitlist").select("id,city,email,user_id,push,source,lat,lng,created_at,notified_at")
            .order("created_at", { ascending: false }).limit(300),
          db.from("regions").select("*").order("sort"),
        ]);
        if (cities.error) throw cities.error;
        const list = rows.data ?? [];
        return json({
          cities: cities.data ?? [],
          rows: list,
          regions: regions.data ?? [],
          people: await profilesById(db, list.map((r) => r.user_id).filter(Boolean)),
        });
      }
      case "inbox_status": {
        const st = String(b.status);
        if (!["neu", "erledigt", "spam"].includes(st)) throw new Bad("Status ungültig");
        const done = st !== "neu";
        const { error } = await db.from("support_inbox").update({
          status: st, handled_by: done ? me : null, handled_at: done ? new Date().toISOString() : null,
          ...(typeof b.note === "string" ? { note: b.note.slice(0, 2000) || null } : {}),
        }).eq("id", String(b.id));
        if (error) throw error;
        await log(`mail_${st}`, "mail", String(b.id), b.note ? { note: b.note } : null);
        return json({ ok: true });
      }
      case "inbox_reply": {
        const res = await inboxReply(db, me, String(b.id), String(b.text ?? ""));
        await log("mail_reply", "mail", String(b.id), { text: String(b.text).trim(), ...res });
        return json({ ok: true, ...res });
      }
      case "log": {
        const { data } = await db.from("admin_log").select("*").order("created_at", { ascending: false }).limit(300);
        return json({ rows: data ?? [], people: await profilesById(db, (data ?? []).map((l) => l.admin_id)) });
      }
      case "team": return json(await team(db));
      case "team_feed": return json(await teamFeed(db, b.user_id ? String(b.user_id) : undefined));
      case "team_save": {
        if (typeof b.paused === "boolean") {
          await db.from("team_settings").upsert({ id: 1, paused: b.paused, updated_at: new Date().toISOString() });
          await log(b.paused ? "team_pause" : "team_resume", "team");
          return json({ ok: true });
        }
        const v: Record<string, unknown> = {};
        if (typeof b.active === "boolean") v.active = b.active;
        if (b.per_week !== undefined) v.per_week = Math.max(0, Math.min(14, Math.round(Number(b.per_week) || 0)));
        if (!Object.keys(v).length) throw new Bad("Nichts zu speichern");
        const { error } = await db.from("team_members").update(v).eq("user_id", String(b.user_id));
        if (error) throw error;
        await log("team_update", "profile", String(b.user_id), v);
        return json({ ok: true });
      }
      case "team_post": {
        const row = (await teamRows(db)).find((r) => r.user_id === String(b.user_id));
        if (!row) throw new Bad("Keine Team-Person");
        if (b.kind === "message") {
          const body = String(b.body ?? "").trim();
          if (!body) throw new Bad("Nachricht ist leer");
          await db.from("group_members").upsert({ group_id: b.group_id, user_id: row.user_id }, { onConflict: "group_id,user_id", ignoreDuplicates: true });
          const { data, error } = await db.from("group_messages").insert({ group_id: b.group_id, user_id: row.user_id, body: body.slice(0, 1000) }).select("id").single();
          if (error) throw error;
          await log("team_message", "group", String(b.group_id), { as: row.key, body });
          return json({ ok: true, id: data.id });
        }
        const r = await createActivity(db, row, {
          spot_id: b.spot_id || undefined, starts_at: b.starts_at || undefined, note: b.note || undefined,
          activity: b.activity || undefined, announce: b.announce !== false,
        }).catch((e) => { throw new Bad(e instanceof Error ? e.message : String(e)); });
        await log("team_activity", "meetup", r.meetup.id, { as: row.key, spot: r.spot });
        return json({ ok: true, ...r });
      }
      case "team_spots": {
        const q = String(b.q ?? "").trim();
        if (q.length < 2) return json({ rows: [] });
        const { data } = await db.from("spots").select("id,name,kind_label,district").eq("hidden", false).ilike("name", `%${q.replace(/[%_,()]/g, "")}%`)
          .order("fame", { ascending: false, nullsFirst: false }).limit(12);
        return json({ rows: data ?? [] });
      }
      case "spots": {
        // Vorhandene Spots nach Google-ID (für Listen). Namen holt der Browser live über place-details.
        const ids: string[] = Array.isArray(b.ids) ? b.ids.slice(0, 100) : [];
        const { data } = await db.from("spots").select("id,google_place_id,category,lat,lng").in("id", ids);
        return json({ rows: data ?? [] });
      }
      default: return json({ error: "Unbekannte Aktion" }, 400);
    }
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    console.error(action, msg);
    return json({ error: msg }, e instanceof Bad ? 400 : 500);
  }
});
