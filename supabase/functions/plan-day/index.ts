// "Tag planen": Claude wählt 2–7 Stopps aus den Spots, die die App mitschickt.
// Der API-Key liegt nur hier als Secret ANTHROPIC_API_KEY, nie in der App.
// Body: {"prompt": "Entspannter Sonntag mit Brunch", "spots": [{"id","name","category","area","rating"}], "now": "Sa 10:30", "weather": "sonnig 12°"}
// Mit "replace": {"time","kind","current","plan","dayPrompt"} wird nur ein Stopp ersetzt; prompt ist dann der Wunsch dafür.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient } from "npm:@supabase/supabase-js@2";
import { guard } from "../_shared/guard.ts";
import { budget, flush, meter } from "../_shared/budget.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const schema = {
  type: "object",
  properties: {
    title: { type: "string" },
    stops: {
      type: "array",
      items: {
        type: "object",
        properties: {
          time: { type: "string" },
          kind: { type: "string" },
          spotId: { type: "string" },
          note: { type: "string" },
        },
        required: ["time", "kind", "spotId", "note"],
        additionalProperties: false,
      },
    },
  },
  required: ["title", "stops"],
  additionalProperties: false,
};

const system = `Du planst Tage für die App dale ("was gerade wirklich in deiner Nähe los ist").
Wähle 2 bis 7 Stopps (so viele, wie gut in den angegebenen Zeitraum passen, ohne Zeitraum 3 bis 5;
bei einem ganzen Tag oder "open end" 5 bis 7). Jede genannte Lust (z. B. Brunch, Kaffee, Kultur, Essen, Draußen, Feiern)
kommt mindestens einmal vor, jeweils zur passenden Tageszeit (Brunch vormittags, Museum tagsüber, Club erst spät).
Die Art des Orts muss zum Stopp passen: ein Fitnessstudio ist kein Spaziergang, ein Park kein Essen.
ausschließlich aus der mitgeschickten Spot-Liste und nutze deren id als spotId.
Was jemand "lieber nicht" will, meidest du sicher; "gern" bevorzugst du.
Wege passend zum Verkehrsmittel (zu Fuß nah beieinander, mit Rad oder Auto darf es weiter sein).
Achte auf eine sinnvolle Reihenfolge (Frühstück/Kaffee vor Mittag, Bars am Abend), kurze Wege im selben Viertel
und auf Tageszeit und Wetter, falls angegeben. Titel kurz, z. B. "Dein Sonntag im Glockenbach".
Bewertung (Sterne und Anzahl Stimmen) zählt stark: bevorzuge Orte, die vielen Leuten gefallen.
Nimm aber nicht automatisch die bekanntesten Namen. Bei ähnlich guten Orten wähle abwechslungsreich,
die Liste ist bewusst gemischt.
note: ein konkreter, freundlicher Tipp auf Deutsch, höchstens 90 Zeichen. kind: ein Wort wie Frühstück, Spaziergang, Abendessen.`;

// Einen einzelnen Stopp ersetzen (Belal 15.12.): Wunsch wie "eher was Ruhiges".
const swapSystem = `Du ersetzt in einem Tagesplan der App dale genau einen Stopp.
Wähle genau 1 Ort ausschließlich aus der mitgeschickten Spot-Liste (id als spotId), der am besten zum Wunsch passt
und in den Plan passt (Uhrzeit, Art des Stopps, Wege zu den anderen Stopps). Der Wunsch hat Vorrang vor der alten Art.
Bewertung (Sterne und Anzahl Stimmen) zählt stark: unter passenden Orten den beliebteren nehmen.
Kannst du den Wunsch nur am Namen oder an der Kategorie schätzen, wähle den wahrscheinlichsten.
time: die mitgeschickte Uhrzeit. kind: ein Wort. note: ein konkreter Tipp auf Deutsch, höchstens 90 Zeichen,
der kurz sagt, warum der Ort zum Wunsch passt (nichts erfinden, was du nicht weißt).`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (!Deno.env.get("ANTHROPIC_API_KEY")) {
    return Response.json({ error: "ANTHROPIC_API_KEY fehlt" }, { status: 500, headers: cors });
  }
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const blocked = await guard(req, db, cors, { fn: "plan-day", userMax: 15, requireUser: true });
  if (blocked) return blocked;
  // Globales KI-Budget erreicht: kein Fehler, die App macht dann ihren
  // Regel-Tagesplan (TripPlanner.ruleBased), weil keine stops kommen.
  meter(db);
  if ((await budget(db)).claude === "hard") return Response.json({ limited: true }, { headers: cors });
  let body: any = {};
  try { body = await req.json(); } catch { /* leer */ }
  const prompt = String(body.prompt ?? "").slice(0, 300) || "Ein schöner Tag in der Nähe";
  const spots = (Array.isArray(body.spots) ? body.spots : []).slice(0, 60);
  if (spots.length < 2) return Response.json({ error: "zu wenige Spots" }, { status: 400, headers: cors });
  const list = spots
    .map((s: any) =>
      `${String(s.id)} | ${String(s.name ?? "").slice(0, 60)} | ${String(s.category ?? "").slice(0, 40)} | ${String(s.area ?? "").slice(0, 40)} | ${String(s.rating ?? "-").slice(0, 20)}`
    )
    .join("\n");
  const rep = body.replace && typeof body.replace === "object" ? body.replace : null;
  const cut = (v: unknown, n: number) => String(v ?? "").slice(0, n);
  const context = [body.now ? `Jetzt: ${String(body.now).slice(0, 40)}` : "", body.weather ? `Wetter: ${String(body.weather).slice(0, 40)}` : ""]
    .filter(Boolean).join("\n");

  const client = new Anthropic();
  try {
    const res = await client.messages.create({
      model: "claude-opus-5-5",
      max_tokens: rep ? 1200 : 4000,
      system: rep ? swapSystem : system,
      output_config: { effort: "low", format: { type: "json_schema", schema } },
      messages: [{
        role: "user",
        content: rep
          ? `Wunsch für den neuen Stopp: "${prompt}"\nZu ersetzen: ${cut(rep.time, 10)} ${cut(rep.kind, 30)}: ${cut(rep.current, 80)}\n` +
            `Ganzer Plan: ${cut(rep.plan, 600)}\nUrsprünglicher Wunsch für den Tag: ${cut(rep.dayPrompt, 300)}\n${context}\n\n` +
            `Spots (id | name | kategorie | viertel | bewertung):\n${list}`
          : `Wunsch: "${prompt}"\n${context}\n\nSpots (id | name | kategorie | viertel | bewertung):\n${list}`,
      }],
    } as any);
    if (res.stop_reason === "refusal") {
      return Response.json({ error: "abgelehnt" }, { status: 422, headers: cors });
    }
    const text = res.content.find((b: any) => b.type === "text") as any;
    const plan = JSON.parse(text?.text ?? "{}");
    const ids = new Set(spots.map((s: any) => String(s.id)));
    plan.stops = (plan.stops ?? []).filter((s: any) => ids.has(String(s.spotId)));
    if (rep) plan.stops = plan.stops.slice(0, 1);
    await flush();
    return Response.json(plan, { headers: cors });
  } catch (e) {
    if (e instanceof Anthropic.RateLimitError) {
      return Response.json({ error: "zu viele Anfragen" }, { status: 429, headers: cors });
    }
    if (e instanceof Anthropic.APIError) {
      console.error("Claude-Fehler", e.status, e.message);
      return Response.json({ error: "Claude nicht erreichbar" }, { status: 502, headers: cors });
    }
    console.error(e);
    return Response.json({ error: "Plan fehlgeschlagen" }, { status: 500, headers: cors });
  }
});
