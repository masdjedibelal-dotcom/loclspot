// Löscht das eigene Konto (App-Store-Pflicht): Medien im Bucket "moments" und den Auth-Nutzer.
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
  const { data: files } = await admin.storage.from("moments").list(uid, { limit: 1000 });
  if (files?.length) await admin.storage.from("moments").remove(files.map((f) => `${uid}/${f.name}`));
  const { error: delErr } = await admin.auth.admin.deleteUser(uid);
  if (delErr) return Response.json({ error: delErr.message }, { status: 500, headers: cors });
  return Response.json({ deleted: true }, { headers: cors });
});
