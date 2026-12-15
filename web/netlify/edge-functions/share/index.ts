// Teilen-Seiten für Links aus der App:
//   /a/{id}      Aktivität (Vorschau für WhatsApp, iMessage, Instagram …)
//   /@{username} Profil (ohne Daten, nur Hinweis + App laden)
// Mit installierter App öffnet iOS diese Links direkt in dale (Universal Links).
import type { Config, Context } from "https://edge.netlify.com";
import parts from "./partials.json" with { type: "json" };

const env = (k: string, d = "") => (globalThis as any).Netlify?.env.get(k) ?? d;
const SUPABASE_URL = () => env("SUPABASE_URL", "https://udawplxnzxhichyrjtii.supabase.co");
// Öffentlicher anon-Schlüssel (steht auch in der App). Er darf nur die RPC share_meetup lesen.
const SUPABASE_ANON_KEY = () =>
  env(
    "SUPABASE_ANON_KEY",
    "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVkYXdwbHhuenhoaWNoeXJqdGlpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY5NzgyNDcsImV4cCI6MjExMjU1NDI0N30.1HLPtE_8c6SWqAKal_KZPCBZup3Ktr4DeE9PlziuFZY",
  );
const APP_ID = "6845815702";
const TZ = "Europe/Berlin";

type Meetup = {
  activity: string | null;
  starts_at: string | null;
  note: string | null;
  image_url: string | null;
  spots_needed: number | null;
  going: number;
  host_name: string | null;
  group_name: string | null;
  city: string | null;
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const USERNAME = /^[a-z0-9._]{2,30}$/i;
const COLORS = ["c-butter", "c-ice", "c-blush", "c-mint", "c-lav"];

const esc = (s: unknown) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

function dayKey(d: Date) {
  return new Intl.DateTimeFormat("en-CA", { timeZone: TZ, year: "numeric", month: "2-digit", day: "2-digit" }).format(d);
}

/** "Heute 19:00", "Morgen 10:30", "Sa, 14. Dez. 10:30", "Jetzt" */
export function when(iso: string | null, now = new Date()): string {
  if (!iso) return "";
  const t = new Date(iso);
  const time = new Intl.DateTimeFormat("de-DE", { timeZone: TZ, hour: "2-digit", minute: "2-digit" }).format(t);
  const diffMin = (t.getTime() - now.getTime()) / 60000;
  if (diffMin <= 0 && diffMin > -180) return "Jetzt";
  const today = dayKey(now);
  const tomorrow = dayKey(new Date(now.getTime() + 86400000));
  const day = dayKey(t);
  if (day === today) return `Heute ${time}`;
  if (day === tomorrow) return `Morgen ${time}`;
  const date = new Intl.DateTimeFormat("de-DE", { timeZone: TZ, weekday: "short", day: "numeric", month: "short" }).format(t);
  return `${date} ${time}`;
}

function colorFor(id: string) {
  let h = 0;
  for (const c of id) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return COLORS[h % COLORS.length];
}

async function loadMeetup(id: string): Promise<Meetup | null> {
  try {
    const r = await fetch(`${SUPABASE_URL()}/rest/v1/rpc/share_meetup`, {
      method: "POST",
      headers: { apikey: SUPABASE_ANON_KEY(), Authorization: `Bearer ${SUPABASE_ANON_KEY()}`, "Content-Type": "application/json" },
      body: JSON.stringify({ p_id: id }),
      signal: AbortSignal.timeout(3500),
    });
    if (!r.ok) return null;
    const rows = await r.json();
    return Array.isArray(rows) && rows.length ? rows[0] : null;
  } catch {
    return null;
  }
}

function page(o: { url: string; title: string; description: string; image: string; body: string }) {
  return `<!doctype html>
<html lang="de">
<head>
${parts.head}
<title>${esc(o.title)}</title>
<meta name="description" content="${esc(o.description)}">
<meta name="robots" content="noindex">
<meta name="apple-itunes-app" content="app-id=${APP_ID}, app-argument=${esc(o.url)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="dale">
<meta property="og:locale" content="de_DE">
<meta property="og:url" content="${esc(o.url)}">
<meta property="og:title" content="${esc(o.title)}">
<meta property="og:description" content="${esc(o.description)}">
<meta property="og:image" content="${esc(o.image)}">
<meta name="twitter:card" content="summary_large_image">
</head>
<body class="share">
${parts.header}
<main><div class="box">
${o.body}
</div></main>
${parts.footer}
</body>
</html>`;
}

const actions = `
<div class="actions">
  <a class="btn btn-main" href="/app">dale laden und mitmachen</a>
</div>
<p class="hint">Du hast dale schon? Tipp in WhatsApp oder iMessage direkt auf den Link, dann öffnet er sich in der App.</p>`;

function meetupBody(id: string, m: Meetup) {
  const w = when(m.starts_at);
  const where = m.group_name ? `Gruppe ${m.group_name}` : m.city || "";
  const free = m.spots_needed != null ? Math.max(m.spots_needed - m.going, 0) : null;
  const who = m.going > 0 ? `${m.going} ${m.going === 1 ? "Person ist" : "Leute sind"} dabei` : "Sei die erste Person, die mitmacht";
  return `
<div class="acard ${colorFor(id)}">
  ${m.image_url ? `<img class="photo" src="${esc(m.image_url)}" alt="">` : ""}
  <div class="meta">${esc([w, where].filter(Boolean).join(" · "))}</div>
  <div class="quote">${esc(m.activity || "Kommst du mit?")}</div>
  ${m.note ? `<p style="margin-top:10px">${esc(m.note)}</p>` : ""}
  <div class="facts">
    ${m.host_name ? `<span>Gestartet von ${esc(m.host_name)}</span>` : ""}
    <span>${esc(who)}</span>
    ${free != null ? `<span>${free > 0 ? `Noch ${free} ${free === 1 ? "Platz" : "Plätze"} frei` : "Schon voll"}</span>` : ""}
  </div>
</div>${actions}`;
}

const goneBody = `
<div class="acard c-mint" style="text-align:center">
  <div class="quote">Diese Aktivität ist schon vorbei.</div>
  <p class="muted" style="margin-top:10px">Mit dale findest du online, was in deiner Nähe los ist, und erlebst es offline.</p>
</div>${actions}`;

export default async (req: Request, _ctx: Context) => {
  const url = new URL(req.url);
  const origin = url.origin;
  const path = decodeURIComponent(url.pathname).replace(/\/+$/, "");
  const ogDefault = `${origin}/img/og.png`;
  const headers = { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "public, max-age=60, s-maxage=60" };

  if (path.startsWith("/a/")) {
    const id = path.slice(3);
    const m = UUID.test(id) ? await loadMeetup(id) : null;
    if (!m) {
      return new Response(
        page({ url: url.href, title: "Aktivität auf dale", description: "Schau, was in deiner Nähe los ist, und wer mitkommt.", image: ogDefault, body: goneBody }),
        { status: UUID.test(id) ? 200 : 404, headers },
      );
    }
    const w = when(m.starts_at);
    const title = `Kommst du mit? ${m.activity || ""}`.trim();
    const bits = [w, m.going > 0 ? `${m.going} dabei` : null, m.group_name ? `Gruppe ${m.group_name}` : m.city].filter(Boolean);
    const img = m.image_url && /^https:\/\//.test(m.image_url) ? m.image_url : ogDefault;
    return new Response(page({ url: url.href, title, description: `${bits.join(" · ")} – auf dale`, image: img, body: meetupBody(id, m) }), { headers });
  }

  if (path.startsWith("/@")) {
    const name = path.slice(2);
    if (!USERNAME.test(name)) return new Response("Nicht gefunden", { status: 404 });
    // Einladung (Belal 14.12.): ?i=CODE. "App laden" kopiert den Code, damit
    // die App nach der Anmeldung fragt: "@name hat dich eingeladen. Freunde werden?"
    const code = (url.searchParams.get("i") ?? "").toLowerCase();
    const invite = /^[a-z0-9]{6,20}$/.test(code) ? code : "";
    const inviteActions = `
<div class="actions">
  <a class="btn btn-main" href="/app" id="get">dale laden und Freunde werden</a>
</div>
<p class="hint">Nach der Anmeldung fragt dich dale, ob ihr Freunde werdet. Du hast dale schon? Tipp in der Nachricht direkt auf den Link.</p>
<script>
document.getElementById("get").addEventListener("click", function (e) {
  try { navigator.clipboard && navigator.clipboard.writeText("dale-invite:${invite}"); } catch (_) {}
});
</script>`;
    const body = `
<div class="acard c-lav" style="text-align:center">
  <div class="quote">${invite ? `@${esc(name)} lädt dich zu dale ein` : `@${esc(name)} ist auf dale`}</div>
  <p class="muted" style="margin-top:10px">Seht, wo was los ist und wo ihr gerade seid, und macht spontan was zusammen aus.</p>
</div>${invite ? inviteActions : actions}`;
    return new Response(
      page({ url: url.href, title: invite ? `@${name} lädt dich zu dale ein` : `@${name} auf dale`, description: "dale zeigt dir, was um dich herum los ist, und bringt dich mit Leuten zusammen, um es gemeinsam zu erleben.", image: ogDefault, body }),
      { headers: { ...headers, "Cache-Control": "private, max-age=0" } },
    );
  }
  return; // alles andere: normale Seite
};

export const config: Config = { path: ["/a/*", "/@*"] };
