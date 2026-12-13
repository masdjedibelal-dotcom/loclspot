// Demo-Listen mit Titelbild, Fotos, Videos und Notizen (alles frei lizenziert, mit Bildnachweis).
// Bilder/Videos werden direkt von upload.wikimedia.org geladen (Commons erlaubt das ausdrücklich).
import { VOICE } from "./style.ts";
import Anthropic from "npm:@anthropic-ai/sdk";

const UA = { "User-Agent": "locl-demo/1.0 (https://github.com/masdjedibelal-dotcom/loclspot)" };
const FREE = (l: string) => /^(cc0|public domain|cc by(-sa)? ?\d|cc-by(-sa)?-\d|pd)/i.test(l) && !/nc|nd/i.test(l);
const strip = (s: string) => String(s ?? "").replace(/<[^>]+>/g, "").replace(/\s+/g, " ").trim();
const credit = (meta: any) =>
  `${strip(meta?.Artist?.value) || "Wikimedia Commons"} · ${strip(meta?.LicenseShortName?.value) || "CC"} · Wikimedia Commons`.slice(0, 200);

const trace: string[] = [];
async function commons(query: string, kind: "image" | "video") {
  const u = new URL("https://commons.wikimedia.org/w/api.php");
  const p: Record<string, string> = {
    action: "query", format: "json", generator: "search", gsrnamespace: "6", gsrlimit: "15",
    gsrsearch: `${query} filetype:${kind === "image" ? "bitmap" : "video"}`,
  };
  if (kind === "image") Object.assign(p, { prop: "imageinfo", iiprop: "url|extmetadata|size", iiurlwidth: "1080" });
  else Object.assign(p, { prop: "videoinfo", viprop: "url|extmetadata|size|derivatives" });
  Object.entries(p).forEach(([k, v]) => u.searchParams.set(k, v));
  const r = await fetch(u, { headers: UA });
  if (!r.ok) { if (trace.length < 5) trace.push(`${query}: HTTP ${r.status}`); return []; }
  const pages = Object.values((await r.json()).query?.pages ?? {}) as any[];
  return pages.map((pg) => (kind === "image" ? pg.imageinfo?.[0] : pg.videoinfo?.[0])).filter(Boolean)
    .filter((i) => FREE(i.extmetadata?.LicenseShortName?.value ?? ""))
    .filter((i) => !/map|karte|plan|logo|schild|sign|wappen/i.test(new URL(i.url).pathname));
}

const used = new Set<string>();
async function photo(...queries: string[]) {
  for (const q of queries) {
    const all = await commons(q, "image");
    const first = q.split(/\s+/)[0];
    const strong = first.length >= 6 && /^[A-ZÄÖÜ]/.test(first) && !/^(Munich|München|Muenchen)$/i.test(first) ? first.toLowerCase() : null;
    const fits = (i: any) => {
      const f = decodeURIComponent(new URL(i.url).pathname.split("/").pop() ?? "").toLowerCase();
      if (/abfall|müll|muell|trash|garbage|toilet|unfall|polizei|demo|portrait|porträt|19\d\ds|18\d\d/.test(f)) return false;
      return /munich|münchen|muenchen|munchen/.test(f) || (strong !== null && f.includes(strong));
    };
    const ok = all.filter((i) => i.thumburl && fits(i) && !used.has(i.thumburl) && (i.width ?? 0) >= 900 && (i.width ?? 0) >= (i.height ?? 0) && /\.jpe?g$/i.test(new URL(i.url).pathname));
    if (!ok.length) continue;
    const i = ok[Math.floor(Math.random() * Math.min(ok.length, 3))];
    used.add(i.thumburl);
    return { url: i.thumburl as string, credit: credit(i.extmetadata) };
  }
  return null;
}

/** Kurzes Video mit MP4/H.264-Fassung (iOS spielt kein WebM). */
async function video(query: string, must?: string) {
  const vids = (await commons(query, "video"))
    .filter((i: any) => !must || decodeURIComponent(new URL(i.url).pathname).toLowerCase().includes(must.toLowerCase()));
  if (trace.length < 30) trace.push(`Video ${query}: ${vids.length} frei, Formate ${[...new Set(vids.flatMap((i: any) => (i.derivatives ?? []).map((d: any) => String(d.type).split(";")[0])))].join(",")}, z. B. ${vids[0]?.url ?? "-"}`);
  for (const i of vids) {
    if (Number(i.duration ?? 0) > 120) continue;
    const mp4 = (i.derivatives ?? []).filter((d: any) => /^video\/(mp4|quicktime)/.test(String(d.type)))
      .sort((a: any, b: any) => Math.abs((a.height ?? 0) - 720) - Math.abs((b.height ?? 0) - 720))[0];
    if (mp4?.src) return { url: mp4.src as string, credit: credit(i.extmetadata) };
    // Original als MP4/MOV (Handy-Videos sind H.264, spielt iOS ab), höchstens 40 MB
    if (/\.(mp4|mov|m4v)$/i.test(new URL(i.url).pathname) && Number(i.size ?? 0) < 40e6) return { url: i.url.split("?")[0] as string, credit: credit(i.extmetadata) };
  }
  return null;
}

// Allgemeine Motive je Kategorie, falls es zum Ort selbst kein freies Foto gibt
const THEME: Record<string, string[]> = {
  cafe: ["Munich cafe", "Café München", "cappuccino"], food: ["Munich restaurant", "Restaurant München", "Wirtshaus München"],
  bar: ["Munich bar", "cocktail bar", "Bar München"], nightlife: ["Munich nightlife", "Munich club"],
  outdoor: ["Englischer Garten München", "Isar München", "Biergarten München"], culture: ["Museum München", "Pinakothek"],
  other: ["München Altstadt", "Munich street"],
};

const coverSchema = {
  type: "object", additionalProperties: false, required: ["covers"],
  properties: { covers: { type: "array", items: {
    type: "object", additionalProperties: false, required: ["i", "queries"],
    properties: { i: { type: "integer" }, queries: { type: "array", items: { type: "string" } } },
  } } },
};

/** Claude schlägt pro Liste 3 Suchbegriffe für ein passendes, fotogenes Münchner Motiv vor. */
async function coverQueries(lists: { title: string; places: string[] }[]) {
  if (!Deno.env.get("ANTHROPIC_API_KEY")) return [];
  try {
    const res = await new Anthropic().messages.create({
      model: "claude-opus-5-5", max_tokens: 4000,
      output_config: { effort: "low", format: { type: "json_schema", schema: coverSchema } },
      messages: [{ role: "user", content: `Für jede Ortsliste einer Münchner App brauche ich ein Titelbild aus Wikimedia Commons. Gib pro Liste 3 kurze Suchbegriffe (2-4 Wörter, englisch oder deutsch), die auf Commons sicher schöne, querformatige Fotos eines bekannten, passenden Münchner Motivs finden (z. B. "Viktualienmarkt Munich", "Englischer Garten Monopteros", "Munich skyline Frauenkirche"). Keine Personen, keine Logos.\n${lists.map((l, i) => `${i}: ${l.title} (${l.places.slice(0, 5).join(", ")})`).join("\n")}` }],
    } as any);
    const t = res.content.find((b: any) => b.type === "text") as any;
    return (JSON.parse(t?.text ?? "{}").covers ?? []) as { i: number; queries: string[] }[];
  } catch (e) { console.error("covers", e); return []; }
}

const notesSchema = {
  type: "object", additionalProperties: false, required: ["notes"],
  properties: { notes: { type: "array", items: {
    type: "object", additionalProperties: false, required: ["i", "note"], properties: { i: { type: "integer" }, note: { type: "string" } },
  } } },
};

async function writeNotes(owner: string, title: string, places: string[]) {
  if (!Deno.env.get("ANTHROPIC_API_KEY") || !places.length) return [];
  try {
    const res = await new Anthropic().messages.create({
      model: "claude-opus-5-5", max_tokens: 4000,
      system: "Du schreibst persönliche Notizen für Ortslisten in einer Münchner Social-App (Testdaten, als Demo markiert). Deutsch, locker, konkret, wie echte Menschen. Keine Werbung, keine erfundenen Fakten wie Preise oder Öffnungszeiten.\n\n" + VOICE,
      output_config: { effort: "low", format: { type: "json_schema", schema: notesSchema } },
      messages: [{ role: "user", content: `${owner} hat die Liste "${title}". Schreib zu diesen Orten je 1-2 kurze Sätze, warum sie drauf sind (Lieblingsplatz, was man bestellt, wann man hingeht):\n${places.map((p, i) => `${i}: ${p}`).join("\n")}` }],
    } as any);
    const t = res.content.find((b: any) => b.type === "text") as any;
    return (JSON.parse(t?.text ?? "{}").notes ?? []) as { i: number; note: string }[];
  } catch (e) { console.error("notes", e); return []; }
}

/** Ergänzt Titelbild, Notizen, Fotos und ein paar Videos für Listen von Demo-Bots. */
export async function listMedia(db: any, opts: { videos?: number; force?: boolean } = {}) {
  const log: string[] = [];
  let videosLeft = opts.videos ?? 3;
  const { data: lists, error } = await db.from("lists")
    .select("id, title, cover_url, owner:profiles!lists_owner_id_fkey(display_name, bio, is_demo), items:list_spots(spot_id, position, note, media_url)")
    .eq("is_public", true);
  if (error) return { error: error.message };
  const { data: names } = await db.from("demo_places").select("name, spot_id, spot:spots(category)");
  const catOf = new Map<string, string>((names ?? []).map((n: any) => [n.spot_id, n.spot?.category ?? "other"]));
  const nameOf = new Map<string, string>((names ?? []).map((n: any) => [n.spot_id, n.name]));
  const demoLists = (lists ?? []).filter((x: any) => x.owner?.is_demo);
  for (const l of lists ?? []) if (l.cover_url && !opts.force) used.add(l.cover_url);
  const needCover = demoLists.filter((l: any) => !l.cover_url || opts.force);
  const cq = await coverQueries(needCover.map((l: any) => ({ title: l.title, places: (l.items ?? []).map((it: any) => nameOf.get(it.spot_id)).filter(Boolean) })));
  const queriesFor = new Map<string, string[]>(cq.filter((c) => needCover[c.i]).map((c) => [needCover[c.i].id, c.queries]));
  for (const l of demoLists) {
    const items = [...(l.items ?? [])].sort((a: any, b: any) => a.position - b.position);
    // Notizen: etwa die Hälfte der Einträge soll eine haben
    const without = items.filter((it: any) => !it.note && nameOf.get(it.spot_id));
    const want = Math.max(0, Math.ceil(items.length / 2) - (items.length - without.length));
    if (want > 0) {
      const pick = without.slice(0, want);
      const notes = await writeNotes(l.owner.display_name, l.title, pick.map((it: any) => nameOf.get(it.spot_id) ?? ""));
      for (const n of notes) {
        const it = pick[n.i];
        if (it) await db.from("list_spots").update({ note: String(n.note).slice(0, 300) }).eq("list_id", l.id).eq("spot_id", it.spot_id);
      }
    }
    // Titelbild: erster Ort mit Foto, sonst Thema der Liste
    if (!l.cover_url || opts.force) {
      const firstItem = items.find((it: any) => nameOf.get(it.spot_id));
      const first = firstItem ? nameOf.get(firstItem.spot_id) : null;
      const theme = THEME[firstItem ? catOf.get(firstItem.spot_id) ?? "other" : "other"] ?? THEME.other;
      const c = await photo(...(queriesFor.get(l.id) ?? []), ...(first ? [`${first} München`] : []), ...theme, "München Altstadt");
      if (c) await db.from("lists").update({ cover_url: c.url }).eq("id", l.id);
      else log.push(`kein Titelbild: ${l.title}`);
    }
    // Medien: jeder dritte Eintrag ein Foto, pro Liste höchstens ein Video
    let videoDone = false, tries = 0;
    for (const [k, it] of items.entries()) {
      if (it.media_url && !opts.force) continue;
      const name = nameOf.get(it.spot_id);
      if (!name) continue;
      if (!videoDone && videosLeft > 0 && tries < 4 && catOf.get(it.spot_id) === "outdoor") {
        tries++;
        // Nur Videos, die wirklich den Ort zeigen (keine Ersatzmotive)
        // Freie Videos gibt es praktisch nur von bekannten öffentlichen Orten (Eisbach, Märkte, Parks)
        const key = catOf.get(it.spot_id) === "outdoor" ? String(name).split(/[\s'-]+/).find((w) => w.length >= 6)?.slice(0, 6) : undefined;
        const v = key ? (await video(String(name), key) ?? await video(`${key} München`, key)) : null;
        if (v) {
          await db.from("list_spots").update({ media_url: v.url, media_type: "video", media_credit: v.credit }).eq("list_id", l.id).eq("spot_id", it.spot_id);
          videoDone = true; videosLeft--; log.push(`Video: ${name}`);
          continue;
        }
      }
      if (k % 3 !== 0) continue;
      const p = await photo(`${name} München`);
      if (p) await db.from("list_spots").update({ media_url: p.url, media_type: "image", media_credit: p.credit }).eq("list_id", l.id).eq("spot_id", it.spot_id);
    }
  }
  // Communities von Bots: Titelbild passend zum Thema
  const { data: groups } = await db.from("groups").select("id, name, about, cover_url, owner:profiles!groups_owner_id_fkey(is_demo)").eq("is_public", true);
  const demoGroups = (groups ?? []).filter((g: any) => g.owner?.is_demo);
  for (const g of groups ?? []) if (g.cover_url && !opts.force) used.add(g.cover_url);
  const gNeed = demoGroups.filter((g: any) => !g.cover_url || opts.force);
  const gq = await coverQueries(gNeed.map((g: any) => ({ title: `Community "${g.name}"`, places: [String(g.about ?? "")] })));
  for (const c of gq) {
    const g = gNeed[c.i];
    if (!g) continue;
    const p = await photo(...c.queries, "München Altstadt");
    if (p) await db.from("groups").update({ cover_url: p.url }).eq("id", g.id); else log.push(`kein Titelbild: ${g.name}`);
  }
  return { lists: demoLists.length, groups: gNeed.length, videosLeft, log, trace: trace.splice(0, 30) };
}
