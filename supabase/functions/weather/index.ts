// Aktuelles Wetter für "Passt gerade" im Home (Belal 14.12.: nicht nur Zeit,
// auch Wetter). Quelle: Bright Sky (https://brightsky.dev), freie Daten des
// Deutschen Wetterdienstes, ohne Schlüssel und auch kommerziell nutzbar
// (Quelle: Deutscher Wetterdienst). Open-Meteo ist kostenlos nur nicht-kommerziell.
//
// Die App fragt über diese Funktion, damit kein Dritter die Position der
// Nutzer sieht. Koordinaten werden auf ~5 km gerundet und 20 Min. gemerkt.
// Body: {"lat": 48.13, "lng": 11.57}
// Antwort: {"temp": 4.2, "condition": "rain", "icon": "rain", "rain": true, "sunny": false, "cold": true}
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { guard } from "../_shared/guard.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

type Out = { temp: number | null; condition: string | null; icon: string | null; rain: boolean; sunny: boolean; cold: boolean };
const cache = new Map<string, { at: number; out: Out }>();

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  let body: { lat?: unknown; lng?: unknown };
  try {
    body = await req.json();
  } catch {
    return Response.json({ error: "Ungültiger Body" }, { status: 400, headers: cors });
  }
  const lat = Number(body.lat), lng = Number(body.lng);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
    return Response.json({ error: "Ungültige Position" }, { status: 400, headers: cors });
  }
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const blocked = await guard(req, db, cors, { fn: "weather", userMax: 300, requireUser: true });
  if (blocked) return blocked;

  // Auf ~5 km runden: reicht fürs Wetter und verrät nichts Genaues.
  const la = Math.round(lat * 20) / 20, ln = Math.round(lng * 20) / 20;
  const key = `${la},${ln}`;
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < 20 * 60 * 1000) return Response.json(hit.out, { headers: cors });

  try {
    const r = await fetch(`https://api.brightsky.dev/current_weather?lat=${la}&lon=${ln}`, {
      headers: { "User-Agent": "dale-app" },
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) return Response.json({ error: `Wetter ${r.status}` }, { status: 502, headers: cors });
    const w = (await r.json())?.weather ?? {};
    const temp = typeof w.temperature === "number" ? w.temperature : null;
    const condition = typeof w.condition === "string" ? w.condition : null;
    const icon = typeof w.icon === "string" ? w.icon : null;
    const precip = [w.precipitation_10, w.precipitation_30, w.precipitation_60].find((x) => typeof x === "number") ?? 0;
    const wet = ["rain", "sleet", "snow", "hail", "thunderstorm"];
    const rain = (condition != null && wet.includes(condition)) || precip >= 0.2 || (icon != null && /rain|sleet|snow|hail|thunder/.test(icon));
    const sunny = !rain && icon != null && /^(clear|partly-cloudy)-day$/.test(icon);
    const cold = temp != null && temp < 6;
    const out: Out = { temp, condition, icon, rain, sunny, cold };
    cache.set(key, { at: Date.now(), out });
    return Response.json(out, { headers: cors });
  } catch (e) {
    return Response.json({ error: String(e) }, { status: 502, headers: cors });
  }
});
