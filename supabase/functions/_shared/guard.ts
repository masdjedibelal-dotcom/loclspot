// Schutz für teure Edge Functions (Google Places, Claude): wer ruft auf, und Tageslimit.
// Zählt in der Tabelle function_usage über die Datenbankfunktion rate_hit (nur Service-Rolle).
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

type Limits = { fn: string; userMax: number; anonMax?: number; requireUser?: boolean };

export async function guard(req: Request, db: SupabaseClient, cors: Record<string, string>, l: Limits): Promise<Response | null> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  let uid: string | null = null;
  if (token) {
    const { data } = await db.auth.getUser(token);
    uid = data?.user?.id ?? null;
  }
  if (!uid && l.requireUser) {
    return Response.json({ error: "Bitte melde dich an." }, { status: 401, headers: cors });
  }
  const ip = (req.headers.get("x-forwarded-for") ?? "").split(",")[0].trim() || "unbekannt";
  const key = uid ? `user:${uid}` : `ip:${ip}`;
  const max = uid ? l.userMax : (l.anonMax ?? 0);
  const { data: ok, error } = await db.rpc("rate_hit", { p_key: key, p_fn: l.fn, p_max: max });
  if (error) {
    console.error("rate_hit", error.message);
    // Zähler kaputt: bei kostenpflichtigen Aufrufen lieber ablehnen.
    return Response.json({ error: "Gerade nicht verfügbar. Versuch es gleich nochmal." }, { status: 503, headers: cors });
  }
  if (ok === false) {
    return Response.json({ error: "Tageslimit erreicht. Morgen geht es weiter." }, { status: 429, headers: cors });
  }
  return null;
}
