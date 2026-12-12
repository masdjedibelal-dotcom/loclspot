// Demo-Listen mit Titelbild, Fotos, Videos und Notizen (alles frei lizenziert, mit Bildnachweis).
// Bilder/Videos werden direkt von upload.wikimedia.org geladen (Commons erlaubt das ausdrücklich).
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
    .filter((i) => !/map|karte|plan|logo|schild|sign|wappen/i.test(i.url));
}

async function photo(...queries: string[]) {
  for (const q of queries) {
    const all = await commons(q, "image");
    const ok = all.filter((i) => i.thumburl && (i.width ?? 0) >= 900 && /\.jpe?g$/i.test(i.url));
    if (trace.length < 12) trace.push(`${q}: ${all.length} frei, ${ok.length} passend, z. B. ${all[0]?.url ?? "-"} ${all[0]?.width ?? ""}`);
    if (!ok.length) continue;
    const i = ok[Math.floor(Math.random() * Math.min(ok.length, 5))];
    return { url: i.thumburl as string, credit: credit(i.extmetadata) };
  }
  return null;
}

/** Kurzes Video mit MP4/H.264-Fassung (iOS spielt kein WebM). */
async function video(query: string) {
  for (const i of await commons(query, "video")) {
    if (Number(i.duration ?? 0) > 120) continue;
    const mp4 = (i.derivatives ?? []).filter((d: any) => String(d.type).startsWith("video/mp4"))
      .sort((a: any, b: any) => Math.abs((a.height ?? 0) - 720) - Math.abs((b.height ?? 0) - 720))[0];
    if (mp4?.src) return { url: mp4.src as string, credit: credit(i.extmetadata) };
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
      system: "Du schreibst persönliche Notizen für Ortslisten in einer Münchner Social-App (Testdaten, als Demo markiert). Deutsch, locker, konkret, wie echte Menschen. Keine Werbung, keine erfundenen Fakten wie Preise oder Öffnungszeiten.",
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
  for (const l of (lists ?? []).filter((x: any) => x.owner?.is_demo)) {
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
      const c = await photo(...(first ? [`${first} München`, `${first}`] : []), ...theme, "München Stadt");
      if (c) await db.from("lists").update({ cover_url: c.url }).eq("id", l.id);
      else log.push(`kein Titelbild: ${l.title}`);
    }
    // Medien: jeder dritte Eintrag ein Foto, pro Liste höchstens ein Video
    let videoDone = false;
    for (const [k, it] of items.entries()) {
      if (it.media_url && !opts.force) continue;
      const name = nameOf.get(it.spot_id);
      if (!name) continue;
      if (!videoDone && videosLeft > 0 && k === 1) {
        const v = await video(`${name} München`) ?? await video(String(name)) ?? await video(THEME[catOf.get(it.spot_id) ?? "other"]?.[0] ?? "München");
        if (v) {
          await db.from("list_spots").update({ media_url: v.url, media_type: "video", media_credit: v.credit }).eq("list_id", l.id).eq("spot_id", it.spot_id);
          videoDone = true; videosLeft--; log.push(`Video: ${name}`);
          continue;
        }
      }
      if (k % 3 !== 0) continue;
      const p = await photo(`${name} München`, String(name));
      if (p) await db.from("list_spots").update({ media_url: p.url, media_type: "image", media_credit: p.credit }).eq("list_id", l.id).eq("spot_id", it.spot_id);
    }
  }
  return { lists: (lists ?? []).filter((x: any) => x.owner?.is_demo).length, videosLeft, log, trace: trace.splice(0, 12) };
}
