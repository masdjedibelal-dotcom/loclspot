// Importiert öffentliche Events in Deutschland aus der Ticketmaster Discovery API
// (Konzerte, Partys, Comedy, Sport, Kultur) für die nächsten 30 Tage.
// Externe Events sind allgemeine Events (source = 'ticketmaster'); Nutzer-Events bleiben unberührt.
// Danach werden sie per Koordinaten dem nächsten Spot zugeordnet, vergangene werden gelöscht.
// Schutz vor zu vielen Abrufen: höchstens ein Lauf pro 20 Stunden.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const DAYS = 30;
const PAGE_SIZE = 200; // Ticketmaster: size * page darf 1000 nicht überschreiten
const MAX_PAGES = 5;

type TmEvent = {
  id: string;
  name: string;
  url?: string;
  info?: string;
  images?: { url: string; width: number; ratio?: string }[];
  dates?: { start?: { dateTime?: string; localDate?: string }; end?: { dateTime?: string } };
  classifications?: { segment?: { name?: string }; genre?: { name?: string } }[];
  _embedded?: {
    venues?: { name?: string; city?: { name?: string }; location?: { latitude?: string; longitude?: string } }[];
  };
};

function category(e: TmEvent): string {
  const c = e.classifications?.[0];
  const seg = c?.segment?.name ?? "";
  const genre = (c?.genre?.name ?? "").toLowerCase();
  if (/dance|electronic|hip-hop|rap|techno|house|club/.test(genre)) return "party";
  if (seg === "Music") return "konzert";
  if (/comedy/.test(genre)) return "comedy";
  if (seg === "Sports") return "sport";
  if (seg === "Arts & Theatre" || seg === "Film") return "kultur";
  return "sonstiges";
}

function bestImage(e: TmEvent): string | null {
  const imgs = (e.images ?? []).filter((i) => i.ratio === "16_9");
  const list = imgs.length ? imgs : e.images ?? [];
  list.sort((a, b) => b.width - a.width);
  return list[0]?.url ?? null;
}

const iso = (d: Date) => d.toISOString().slice(0, 19) + "Z";
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

Deno.serve(async () => {
  const key = Deno.env.get("TICKETMASTER_KEY");
  if (!key) return Response.json({ error: "TICKETMASTER_KEY fehlt" }, { status: 500 });
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const source = "ticketmaster";

  const { data: last } = await db.from("import_runs").select("started_at")
    .eq("source", source).is("error", null).not("finished_at", "is", null)
    .order("started_at", { ascending: false }).limit(1).maybeSingle();
  if (last && Date.now() - new Date(last.started_at).getTime() < 20 * 3600 * 1000) {
    return Response.json({ skipped: true, reason: "letzter Lauf < 20h" });
  }
  const { data: run } = await db.from("import_runs").insert({ source }).select("id").single();

  let requests = 0;
  let upserted = 0;
  try {
    const now = new Date();
    for (let d = 0; d < DAYS; d++) {
      const from = new Date(now.getTime() + d * 86400000);
      const to = new Date(from.getTime() + 86400000);
      for (let page = 0; page < MAX_PAGES; page++) {
        const q = new URLSearchParams({
          apikey: key, countryCode: "DE", locale: "*", size: String(PAGE_SIZE), page: String(page),
          startDateTime: iso(from), endDateTime: iso(to), sort: "date,asc",
        });
        const url = `https://app.ticketmaster.com/discovery/v2/events.json?${q}`;
        let res = await fetch(url);
        requests++;
        if (res.status === 429) { // Limit: 5 Abrufe pro Sekunde
          await sleep(1500);
          res = await fetch(url);
          requests++;
        }
        if (!res.ok) throw new Error(`Ticketmaster ${res.status}: ${(await res.text()).slice(0, 300)}`);
        const body = await res.json();
        const events: TmEvent[] = body._embedded?.events ?? [];
        const rows = events.flatMap((e) => {
          const v = e._embedded?.venues?.[0];
          const starts = e.dates?.start?.dateTime ??
            (e.dates?.start?.localDate ? `${e.dates.start.localDate}T20:00:00+01:00` : null);
          if (!starts) return [];
          const ends = e.dates?.end?.dateTime;
          const lat = v?.location?.latitude ? Number(v.location.latitude) : null;
          const lng = v?.location?.longitude ? Number(v.location.longitude) : null;
          return [{
            source, external_id: e.id, title: e.name.slice(0, 200),
            description: e.info ? e.info.slice(0, 1000) : null,
            starts_at: starts, ends_at: ends && ends > starts ? ends : null,
            ticket_url: e.url ?? null, image_url: bestImage(e),
            venue_name: v?.name ?? null, city: v?.city?.name ?? null,
            category: category(e), lat, lng, is_public: true, synced_at: new Date().toISOString(),
          }];
        });
        // Doppelte IDs innerhalb eines Batches vermeiden
        const unique = [...new Map(rows.map((r) => [r.external_id, r])).values()];
        if (unique.length) {
          const { error } = await db.from("events").upsert(unique, { onConflict: "source,external_id" });
          if (error) throw error;
          upserted += unique.length;
        }
        await sleep(250);
        if (page + 1 >= (body.page?.totalPages ?? 0)) break;
      }
    }
    const { data: matched } = await db.rpc("match_external_events");
    await db.from("events").delete().eq("source", source)
      .lt("starts_at", new Date(Date.now() - 86400000).toISOString());
    await db.from("import_runs").update({ finished_at: new Date().toISOString(), inserted: upserted, requests })
      .eq("id", run!.id);
    return Response.json({ upserted, matched, requests });
  } catch (e) {
    await db.from("import_runs").update({
      finished_at: new Date().toISOString(), inserted: upserted, requests, error: String(e),
    }).eq("id", run!.id);
    return Response.json({ error: String(e), upserted, requests }, { status: 500 });
  }
});
