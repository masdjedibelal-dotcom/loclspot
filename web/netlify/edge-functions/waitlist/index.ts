// Warteliste für Städte ohne dale (Belal 15.12.: Start nur in München).
// POST /api/warteliste (Formular auf der Startseite) -> Supabase RPC join_waitlist.
// Mit JavaScript kommt JSON zurück, ohne JavaScript eine Weiterleitung.
import type { Config } from "https://edge.netlify.com";

const env = (k: string, d = "") => (globalThis as any).Netlify?.env.get(k) ?? d;
const SUPABASE_URL = () => env("SUPABASE_URL", "https://udawplxnzxhichyrjtii.supabase.co");
// Öffentlicher anon-Schlüssel (steht auch in der App). join_waitlist ist für anon freigegeben.
const SUPABASE_ANON_KEY = () =>
  env(
    "SUPABASE_ANON_KEY",
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVkYXdwbHhuenhoaWNoeXJqdGlpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY5NzgyNDcsImV4cCI6MjExMjU1NDI0N30.1HLPtE_8c6SWqAKal_KZPCBZup3Ktr4DeE9PlziuFZY",
  );

export default async (req: Request) => {
  if (req.method !== "POST") return new Response(null, { status: 303, headers: { Location: "/#nicht-muenchen" } });
  const wantsJson = (req.headers.get("accept") ?? "").includes("application/json");
  const reply = (ok: boolean, error?: string, status = 200) =>
    wantsJson
      ? Response.json(ok ? { ok } : { ok, error }, { status })
      : new Response(null, { status: 303, headers: { Location: `/?warteliste=${ok ? "ok" : "fehler"}#nicht-muenchen` } });

  let city = "", email = "", trap = "";
  try {
    const f = await req.formData();
    city = String(f.get("city") ?? "").trim().slice(0, 60);
    email = String(f.get("email") ?? "").trim().toLowerCase().slice(0, 200);
    trap = String(f.get("website") ?? "");
  } catch {
    return reply(false, "Ungültige Anfrage", 400);
  }
  // Honigtopf: Bots füllen das versteckte Feld aus. Still "ok" sagen.
  if (trap) return reply(true);
  if (city.length < 2) return reply(false, "Bitte gib deine Stadt an.", 400);
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return reply(false, "Bitte gib eine gültige E-Mail an.", 400);

  try {
    const r = await fetch(`${SUPABASE_URL()}/rest/v1/rpc/join_waitlist`, {
      method: "POST",
      headers: { apikey: SUPABASE_ANON_KEY(), Authorization: `Bearer ${SUPABASE_ANON_KEY()}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_city: city, p_email: email, p_source: "web" }),
    });
    if (!r.ok) {
      console.error("join_waitlist", r.status, await r.text());
      return reply(false, "Hat nicht geklappt. Versuch es bitte gleich nochmal.", 502);
    }
  } catch (e) {
    console.error("join_waitlist", e);
    return reply(false, "Hat nicht geklappt. Versuch es bitte gleich nochmal.", 502);
  }
  return reply(true);
};

export const config: Config = { path: "/api/warteliste" };
