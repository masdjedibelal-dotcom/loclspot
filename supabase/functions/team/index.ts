// dale-Redaktionsteam: Cron (action "tick") und einmaliger Umbau der Demo-Bots (action "setup").
// Geschützt wie "demo" über x-demo-secret (gleicher Hash). Ohne Google und ohne Claude.
// setup: {"action":"setup"} = Probelauf (zählt nur), {"action":"setup","write":true} = ausführen.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { ROSTER, bio, displayName, groupsFor, username, tick } from "../_shared/team.ts";

const SECRET_SHA256 = "1853170d0c4ff26e7587b9365754339779eab57366234be95fd6238127bcc5fa";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

// Alte Bot-Gruppen -> passende dale-Gruppe (echte Mitglieder ziehen um).
const GROUP_MAP: Record<string, string> = {
  "Isar Runners": "Laufen an der Isar", "Afterwork Drinks": "Afterwork & Drinks", "Boulder & Bier": "Bouldern & danach was trinken",
  "Spieleabend Glockenbach": "Spieleabend & Pub-Quiz", "Wochenend-Abenteuer": "Wandern & Berge", "Kultur & Kino": "Kultur, Kino & Comedy",
  "Neu in München": "Neu in der Stadt", "Brunch Club": "Kaffee & Brunch",
};

async function all(table: string, cols: string, f: (q: any) => any) {
  const out: any[] = [];
  for (let from = 0; ; from += 1000) {
    const { data, error } = await f(db.from(table).select(cols)).range(from, from + 999);
    if (error) throw new Error(`${table}: ${error.message}`);
    out.push(...(data ?? []));
    if ((data ?? []).length < 1000) return out;
  }
}

async function setup(write: boolean) {
  const r: Record<string, unknown> = { write };
  const bots = await all("profiles", "id,username", (q) => q.eq("is_demo", true));
  const byName = new Map(bots.map((b: any) => [b.username, b.id]));
  const team = ROSTER.map((m) => ({ m, id: byName.get(m.from) ?? byName.get(username(m)) }));
  const missing = team.filter((t) => !t.id).map((t) => t.m.from);
  if (missing.length) throw new Error(`Bots fehlen: ${missing.join(", ")}`);
  const teamIds = new Set(team.map((t) => t.id as string));
  const allIds = bots.map((b: any) => b.id as string);
  const goneIds = allIds.filter((id) => !teamIds.has(id));
  const isBot = new Set(allIds);
  r.team = team.length; r.delete_accounts = goneIds.length;

  const { data: dale } = await db.from("profiles").select("id").eq("username", "dale").single();
  const { data: daleGroups } = await db.from("groups").select("id,name").eq("owner_id", dale!.id);
  const daleGroup = new Map((daleGroups ?? []).map((g: any) => [g.name, g.id]));

  // 1) Bot-Gruppen: echte Mitglieder umziehen, Gruppe löschen
  const botGroups = await all("groups", "id,name", (q) => q.in("owner_id", allIds));
  const moves: any[] = [];
  for (const g of botGroups) {
    const target = daleGroup.get(GROUP_MAP[g.name] ?? "");
    const mem = await all("group_members", "user_id", (q) => q.eq("group_id", g.id));
    for (const x of mem) if (!isBot.has(x.user_id) && target) moves.push({ group_id: target, user_id: x.user_id });
  }
  r.groups_delete = botGroups.map((g: any) => g.name); r.members_move = moves.length;

  // 2) Aktivitäten: alle Bot-Aktivitäten löschen (Belal 15.12.: keine Fake-Aktivitäten), auch mit echten Zusagen
  const meetups = await all("meetups", "id", (q) => q.in("host_id", allIds));
  r.meetups_delete = meetups.length;
  r.meetups_with_real_joins = (await db.from("meetup_joins").select("meetup_id", { count: "exact", head: true })
    .in("meetup_id", meetups.length ? meetups.map((m: any) => m.id) : ["00000000-0000-0000-0000-000000000000"])
    .not("user_id", "in", `(${allIds.join(",")})`)).count ?? 0;
  const teamGroups = team.map((t) => ({ key: t.m.key, groups: groupsFor(t.m, [...daleGroup.keys()]) }));
  r.team_groups = Object.fromEntries(teamGroups.map((x) => [x.key, x.groups]));

  // 3) Zählen, was sonst wegfällt
  const cnt = async (t: string, col: string, ids = allIds) => (await db.from(t).select("*", { count: "exact", head: true }).in(col, ids)).count ?? 0;
  r.bot_joins_delete = await cnt("meetup_joins", "user_id");
  r.group_messages_delete = await cnt("group_messages", "user_id");
  r.lists_delete = await cnt("lists", "owner_id");
  r.moments_delete = await cnt("moments", "author_id");
  r.dms_from_bots_delete = await cnt("direct_messages", "sender_id");
  r.bot_follows_delete = await cnt("follows", "follower_id");
  if (!write) return r;

  // ---------- ausführen ----------
  if (moves.length) await db.from("group_members").upsert(moves, { onConflict: "group_id,user_id", ignoreDuplicates: true });
  for (const g of botGroups) await db.from("groups").delete().eq("id", g.id);
  for (let i = 0; i < meetups.length; i += 100) await db.from("meetups").delete().in("id", meetups.slice(i, i + 100).map((m: any) => m.id));
  await db.from("meetup_joins").delete().in("user_id", allIds);
  await db.from("group_messages").delete().in("user_id", allIds);
  await db.from("meetup_messages").delete().in("user_id", allIds);
  await db.from("lists").delete().in("owner_id", allIds);
  const moms = await all("moments", "id,media_path", (q) => q.in("author_id", allIds));
  const paths = moms.map((m: any) => m.media_path).filter(Boolean);
  for (let i = 0; i < paths.length; i += 100) await db.storage.from("moments").remove(paths.slice(i, i + 100));
  await db.from("moments").delete().in("author_id", allIds);
  await db.from("direct_messages").delete().in("sender_id", allIds);
  await db.from("follows").delete().in("follower_id", allIds);
  for (const t of ["moment_reactions", "message_reactions", "spot_visits", "spot_plans", "spot_saves", "spot_questions", "spot_answers", "event_attendees", "demo_state", "demo_days", "demo_personas", "friend_locations"]) {
    const { error } = await db.from(t).delete().in("user_id", allIds);
    if (error) console.error(t, error.message);
  }
  // Team-Profile kennzeichnen
  for (const t of team) {
    const { error } = await db.from("profiles").update({
      display_name: displayName(t.m), username: username(t.m), bio: bio(t.m), interests: t.m.interests, is_demo: true,
    }).eq("id", t.id);
    if (error) throw new Error(`Profil ${t.m.key}: ${error.message}`);
  }
  await db.from("team_members").upsert(team.map((t) => ({ user_id: t.id, key: t.m.key, active: true, spot_id: null, since: null })), { onConflict: "user_id" });
  // Gruppen: alle Bot-Mitgliedschaften raus, dann fest in ihre dale-Gruppen
  await db.from("group_members").delete().in("user_id", allIds);
  const gm = teamGroups.flatMap((x) => x.groups.map((g) => ({ group_id: daleGroup.get(g), user_id: team.find((t) => t.m.key === x.key)!.id })));
  await db.from("group_members").upsert(gm, { onConflict: "group_id,user_id", ignoreDuplicates: true });
  r.group_memberships = gm.length;
  // Übrige Konten löschen (Rest fällt per Kaskade weg)
  let deleted = 0;
  for (const id of goneIds) { const { error } = await db.auth.admin.deleteUser(id); if (!error) deleted++; else console.error(id, error.message); }
  r.deleted = deleted;
  return r;
}

Deno.serve(async (req) => {
  const given = new TextEncoder().encode(req.headers.get("x-demo-secret") ?? "");
  const hash = Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", given))).map((b) => b.toString(16).padStart(2, "0")).join("");
  if (hash !== SECRET_SHA256) return Response.json({ error: "nicht erlaubt" }, { status: 401 });
  let body: any = {};
  try { body = await req.json(); } catch { /* leer */ }
  try {
    const out = body.action === "setup" ? await setup(body.write === true) : await tick(db);
    return Response.json(out);
  } catch (e) {
    console.error(e);
    return Response.json({ error: e instanceof Error ? e.message : String(e) }, { status: 500 });
  }
});
