// Einmalige Überarbeitung vorhandener Bot-Texte im neuen Ton (action restyle).
import { VOICE } from "./style.ts";
import Anthropic from "npm:@anthropic-ai/sdk";

const SYSTEM = "Du überarbeitest Texte von Demo-Testnutzern einer Münchner Social-App (dale). Deutsch. Keine echten Personen, keine Werbung, nichts Anstößiges. Ort, Uhrzeit und Sinn bleiben gleich, nur der Text wird lebendiger.\n\n" + VOICE;

async function rewrite(items: { id: string; ctx: string; text: string }[], kind: string, max: number): Promise<Map<string, string>> {
  const out = new Map<string, string>();
  if (!items.length || !Deno.env.get("ANTHROPIC_API_KEY")) return out;
  const schema = {
    type: "object", additionalProperties: false, required: ["texts"],
    properties: { texts: { type: "array", items: { type: "object", additionalProperties: false, required: ["i", "text"], properties: { i: { type: "integer" }, text: { type: "string" } } } } },
  };
  for (let k = 0; k < items.length; k += 40) {
    const chunk = items.slice(k, k + 40);
    try {
      const res = await new Anthropic().messages.create({
        model: "claude-opus-5-5", max_tokens: 8000, system: SYSTEM,
        output_config: { effort: "low", format: { type: "json_schema", schema } },
        messages: [{ role: "user", content: `Schreib diese ${kind} neu (je max. ${max} Zeichen). Jeder Text anders, keine zwei gleich anfangen.\n${chunk.map((c, i) => `${i}: [${c.ctx}] ${c.text}`).join("\n")}` }],
      } as any);
      if (res.stop_reason === "refusal") continue;
      const t = res.content.find((b: any) => b.type === "text") as any;
      for (const r of JSON.parse(t?.text ?? "{}").texts ?? []) if (chunk[r.i] && r.text) out.set(chunk[r.i].id, String(r.text).slice(0, max));
    } catch (e) { console.error("restyle", e); }
  }
  return out;
}

export async function restyle(db: any) {
  const log: string[] = [];
  const { data: places } = await db.from("demo_places").select("name, spot_id");
  const nameOf = new Map<string, string>((places ?? []).map((p: any) => [p.spot_id, p.name]));
  const when = (iso: string) => new Date(iso).toLocaleString("de-DE", { timeZone: "Europe/Berlin", weekday: "short", hour: "2-digit", minute: "2-digit" });

  // Momente der letzten 24 h
  const { data: ms } = await db.from("moments").select("id, caption, created_at, spot_id, author:profiles!moments_author_id_fkey!inner(display_name, is_demo)")
    .eq("author.is_demo", true).gt("created_at", new Date(Date.now() - 864e5).toISOString());
  const mNew = await rewrite((ms ?? []).map((m: any) => ({ id: m.id, ctx: `${m.author.display_name}, ${nameOf.get(m.spot_id) ?? "Spot"}, ${when(m.created_at)}`, text: m.caption ?? "" })), "Bildunterschriften", 90);
  for (const [id, text] of mNew) await db.from("moments").update({ caption: text }).eq("id", id);

  // offene Gesuche
  const { data: gs } = await db.from("meetups").select("id, note, activity, starts_at, spot_id, host:profiles!meetups_host_id_fkey!inner(display_name, is_demo)")
    .eq("host.is_demo", true).gt("expires_at", new Date().toISOString());
  const gNew = await rewrite((gs ?? []).map((g: any) => ({ id: g.id, ctx: `${g.host.display_name}, ${g.activity ?? ""}, ${g.spot_id ? nameOf.get(g.spot_id) ?? "Ort fest" : "Ort offen"}, ${g.starts_at ? "Treffen " + when(g.starts_at) : "Zeit offen"}`, text: g.note ?? "" })), "Gesuche (Uhrzeit im Text muss zur Treffzeit passen)", 120);
  for (const [id, text] of gNew) await db.from("meetups").update({ note: text }).eq("id", id);

  // Notizen in Demo-Listen
  const { data: ls } = await db.from("lists").select("id, title, owner:profiles!lists_owner_id_fkey!inner(display_name, is_demo), items:list_spots(spot_id, note)").eq("owner.is_demo", true);
  const items: { id: string; ctx: string; text: string }[] = [];
  for (const l of ls ?? []) for (const it of l.items ?? []) if (it.note) items.push({ id: `${l.id}|${it.spot_id}`, ctx: `${l.owner.display_name}, Liste "${l.title}", ${nameOf.get(it.spot_id) ?? "Ort"}`, text: it.note });
  const lNew = await rewrite(items, "persönliche Listen-Notizen (1-2 kurze Sätze, keine erfundenen Preise/Öffnungszeiten)", 220);
  for (const [key, text] of lNew) { const [lid, sid] = key.split("|"); await db.from("list_spots").update({ note: text }).eq("list_id", lid).eq("spot_id", sid); }

  const sample = (rows: any[], field: string, m: Map<string, string>) => rows.filter((r) => m.has(r.id)).slice(0, 6).map((r) => `${r[field]} → ${m.get(r.id)}`);
  log.push(`Momente: ${mNew.size}/${ms?.length ?? 0}, Gesuche: ${gNew.size}/${gs?.length ?? 0}, Listen-Notizen: ${lNew.size}/${items.length}`);
  return { log, momente: sample(ms ?? [], "caption", mNew), gesuche: sample(gs ?? [], "note", gNew), listen: items.filter((i) => lNew.has(i.id)).slice(0, 4).map((i) => `${i.text} → ${lNew.get(i.id)}`) };
}
