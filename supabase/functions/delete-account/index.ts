// Löscht das eigene Konto (App-Store-Pflicht): alle eigenen Dateien und den Auth-Nutzer.
// Alle Tabellen hängen per "on delete cascade" am Profil.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data, error } = await admin.auth.getUser(token);
  if (error || !data.user) return Response.json({ error: "Nicht angemeldet" }, { status: 401, headers: cors });
  const uid = data.user.id;
  // Alle eigenen Dateien löschen (DSGVO): Momente, Profilbild, Listen-Medien, Chat-Fotos.
  const wipe = async (bucket: string, dir: string) => {
    const { data: items } = await admin.storage.from(bucket).list(dir, { limit: 1000 });
    const files: string[] = [];
    for (const it of items ?? []) {
      const path = `${dir}/${it.name}`;
      if (it.id === null) await wipe(bucket, path); // Unterordner, z. B. lists/
      else files.push(path);
    }
    if (files.length) await admin.storage.from(bucket).remove(files);
  };
  for (const b of ["moments", "avatars", "media", "chat"]) {
    try { await wipe(b, uid); } catch (e) { console.error("wipe", b, e); }
  }
  // Nutzungsstatistik zu diesem Konto in PostHog löschen (Person + Events).
  // Braucht das Secret POSTHOG_PERSONAL_API_KEY (Scope person:write); fehlt es, überspringen.
  const phKey = Deno.env.get("POSTHOG_PERSONAL_API_KEY");
  if (phKey) {
    try {
      const host = Deno.env.get("POSTHOG_API_HOST") ?? "https://eu.posthog.com";
      const project = Deno.env.get("POSTHOG_PROJECT_ID") ?? "329628";
      const r = await fetch(`${host}/api/projects/${project}/persons/bulk_delete/`, {
        method: "POST",
        headers: { "Authorization": `Bearer ${phKey}`, "Content-Type": "application/json" },
        body: JSON.stringify({ distinct_ids: [uid], delete_events: true }),
      });
      if (!r.ok) console.error("posthog delete", r.status, await r.text());
    } catch (e) { console.error("posthog delete", e); }
  }
  const { error: delErr } = await admin.auth.admin.deleteUser(uid);
  if (delErr) return Response.json({ error: delErr.message }, { status: 500, headers: cors });
  return Response.json({ deleted: true }, { headers: cors });
});
