// Echt wirkende Profilfotos für etwa die Hälfte der Demo-Bots.
// Die Gesichter sind KI-generiert (thispersondoesnotexist.com, StyleGAN): keine echten Personen.
// Nur für Tests; vor dem Launch mit den Bots entfernen (Lizenz des Modells ist nicht-kommerziell).
// Claude prüft jedes Bild (Geschlecht, Alter, Bildfehler) und ordnet es einem passenden Bot zu.
import Anthropic from "npm:@anthropic-ai/sdk";

const hash = (s: string) => { let h = 2166136261; for (const c of s) h = Math.imul(h ^ c.charCodeAt(0), 16777619); return (h >>> 0) / 4294967295; };

const genderSchema = {
  type: "object", additionalProperties: false, required: ["people"],
  properties: { people: { type: "array", items: {
    type: "object", additionalProperties: false, required: ["i", "gender"],
    properties: { i: { type: "integer" }, gender: { type: "string", enum: ["f", "m", "x"] } },
  } } },
};
const faceSchema = {
  type: "object", additionalProperties: false, required: ["faces"],
  properties: { faces: { type: "array", items: {
    type: "object", additionalProperties: false, required: ["i", "gender", "age", "usable"],
    properties: { i: { type: "integer" }, gender: { type: "string", enum: ["f", "m", "x"] }, age: { type: "integer" }, usable: { type: "boolean" } },
  } } },
};

async function ask(content: any[], schema: any) {
  const res = await new Anthropic().messages.create({
    model: "claude-opus-5-5", max_tokens: 4000,
    output_config: { effort: "low", format: { type: "json_schema", schema } },
    messages: [{ role: "user", content }],
  } as any);
  const t = res.content.find((b: any) => b.type === "text") as any;
  return JSON.parse(t?.text ?? "{}");
}

function b64(buf: ArrayBuffer) {
  let s = ""; const a = new Uint8Array(buf);
  for (let i = 0; i < a.length; i += 0x8000) s += String.fromCharCode(...a.subarray(i, i + 0x8000));
  return btoa(s);
}

/** Gibt bis zu `max` Bots (aus der festen Hälfte) ein KI-Foto. Mehrmals aufrufen, bis "offen" 0 ist. */
export async function faces(db: any, max = 8) {
  if (!Deno.env.get("ANTHROPIC_API_KEY")) return { error: "kein ANTHROPIC_API_KEY" };
  const { data: bots } = await db.from("profiles").select("id, display_name, avatar_url, persona:demo_personas(age)").eq("is_demo", true);
  const half = (bots ?? []).filter((b: any) => hash(b.id) < 0.5);
  const todo = half.filter((b: any) => !String(b.avatar_url ?? "").includes("/avatars/demo-faces/"));
  if (!todo.length) return { offen: 0, half: half.length };
  const g = await ask([{ type: "text", text: `Welches Geschlecht verbindet man üblicherweise mit diesen Vornamen? x = unklar.\n${todo.map((b: any, i: number) => `${i}: ${b.display_name}`).join("\n")}` }], genderSchema);
  const want = todo.map((b: any, i: number) => ({ ...b, gender: g.people?.find((p: any) => p.i === i)?.gender ?? "x", age: b.persona?.age ?? 30 }));
  const log: string[] = [];
  let done = 0;
  for (let round = 0; round < 4 && done < max; round++) {
    // 5 frische Gesichter holen und von Claude prüfen lassen
    const imgs: ArrayBuffer[] = [];
    for (let k = 0; k < 5; k++) {
      const r = await fetch(`https://thispersondoesnotexist.com/?${crypto.randomUUID()}`, { headers: { "User-Agent": "locl-demo/1.0" } });
      if (r.ok && (r.headers.get("content-type") ?? "").includes("image")) imgs.push(await r.arrayBuffer());
      await new Promise((ok) => setTimeout(ok, 400));
    }
    if (!imgs.length) { log.push("keine Bilder geladen"); break; }
    const c = await ask([
      ...imgs.map((buf) => ({ type: "image", source: { type: "base64", media_type: "image/jpeg", data: b64(buf) } })),
      { type: "text", text: `Das sind ${imgs.length} KI-generierte Porträts (Index 0 bis ${imgs.length - 1}, in Reihenfolge) für Test-Profile. Schätze je Geschlecht und Alter. usable = false bei sichtbaren Bildfehlern (verzerrte Gesichter, zweite verzerrte Person, Artefakte), bei Kindern/Jugendlichen unter 19 oder über 50.` },
    ], faceSchema);
    for (const f of c.faces ?? []) {
      const buf = imgs[f.i];
      if (!buf || !f.usable || done >= max) continue;
      const bot = want.find((b: any) => !b.got && (b.gender === f.gender || b.gender === "x") && Math.abs(b.age - f.age) <= 8);
      if (!bot) continue;
      const path = `demo-faces/${bot.id}.jpg`;
      const up = await db.storage.from("avatars").upload(path, buf, { contentType: "image/jpeg", upsert: true });
      if (up.error) { log.push(`Upload: ${up.error.message}`); continue; }
      const { data: pub } = db.storage.from("avatars").getPublicUrl(path);
      await db.from("profiles").update({ avatar_url: `${pub.publicUrl}?v=${Date.now()}` }).eq("id", bot.id);
      bot.got = true; done++;
    }
  }
  return { neu: done, offen: want.filter((b: any) => !b.got).length, log };
}
