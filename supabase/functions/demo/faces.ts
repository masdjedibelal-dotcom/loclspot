// Echt wirkende Profilfotos für alle Demo-Bots.
// Die Gesichter sind KI-generiert (thispersondoesnotexist.com, StyleGAN): keine echten Personen.
// Ersatzquelle: gemeinfreie KI-Gesichter auf Wikimedia Commons. Nur für Tests, vor dem Launch mit den Bots entfernen.
// Claude prüft jedes Bild (Geschlecht, Alter, Bildfehler) und ordnet es einem passenden Bot zu.
import Anthropic from "npm:@anthropic-ai/sdk";
import { crypto as stdCrypto } from "jsr:@std/crypto@1";

const md5 = async (b: ArrayBuffer) => Array.from(new Uint8Array(await stdCrypto.subtle.digest("MD5", b))).map((x) => x.toString(16).padStart(2, "0")).join("");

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
    type: "object", additionalProperties: false, required: ["i", "gender", "age", "usable", "why"],
    properties: { i: { type: "integer" }, gender: { type: "string", enum: ["f", "m", "x"] }, age: { type: "integer" }, usable: { type: "boolean" }, why: { type: "string" } },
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

const key = (u: string) => Math.floor(hash(u) * 1e12).toString(36);
const RULE = "usable = true NUR bei einem fotorealistischen Foto eines ganz normalen Menschen, wie ein Handyfoto oder Profilbild in einer Social App. usable = false bei: Fantasy/Elfen/Kostüm/Make-up-Effekten, Gemälde, Zeichnung, 3D-Render, Comic, auffällig künstlichem Look, sichtbaren Bildfehlern (verzerrte Gesichter, zweite verzerrte Person, Artefakte), Wasserzeichen oder Text, Kindern/Jugendlichen unter 19 oder Personen über 50. Ausnahme: ein kleiner Schriftzug ganz unten rechts in der Ecke (z. B. \"StyleGAN2\") ist ok, denn das Bild wird als runder Avatar gezeigt und die Ecke ist dann nicht sichtbar.";
const UA = { "User-Agent": "locl-demo/1.0 (https://github.com/masdjedibelal-dotcom/loclspot)" };

/** Noch nicht vergebene KI-Gesichter von Commons (StyleGAN / thispersondoesnotexist, gemeinfrei). */
async function commonsFaces(db: any): Promise<string[]> {
  const urls = new Set<string>();
  for (const q of ["thispersondoesnotexist", "StyleGAN generated face", "StyleGAN2 portrait", "AI generated face portrait", "GAN generated person"]) {
    const u = new URL("https://commons.wikimedia.org/w/api.php");
    Object.entries({ action: "query", format: "json", generator: "search", gsrnamespace: "6", gsrlimit: "40", gsrsearch: `${q} filetype:bitmap`,
      prop: "imageinfo", iiprop: "url|extmetadata|size", iiurlwidth: "512" }).forEach(([k, v]) => u.searchParams.set(k, v));
    const r = await fetch(u, { headers: UA });
    if (!r.ok) continue;
    for (const pg of Object.values((await r.json()).query?.pages ?? {}) as any[]) {
      const i = pg.imageinfo?.[0];
      const lic = String(i?.extmetadata?.LicenseShortName?.value ?? "");
      if (!i?.thumburl || !/^(public domain|cc0|pd)/i.test(lic)) continue;
      if ((i.width ?? 0) < 400 || Math.abs((i.width ?? 1) / (i.height ?? 1) - 1) > 0.25) continue; // quadratische Porträts
      urls.add(i.thumburl);
    }
  }
  // Dazu ganze Commons-Kategorien mit KI-Gesichtern (z. B. StyleGAN), gefunden über die Kategoriesuche
  const cats = new Set<string>();
  for (const q of ["StyleGAN", "thispersondoesnotexist", "AI-generated faces", "GAN generated faces", "Synthetic faces"]) {
    const u = new URL("https://commons.wikimedia.org/w/api.php");
    Object.entries({ action: "query", format: "json", list: "search", srnamespace: "14", srlimit: "10", srsearch: q }).forEach(([k, v]) => u.searchParams.set(k, v));
    const r = await fetch(u, { headers: UA });
    if (r.ok) for (const x of (await r.json()).query?.search ?? []) if (/face|person|portrait|people|human|stylegan|gesicht/i.test(x.title)) cats.add(x.title);
  }
  for (const cat of [...cats].slice(0, 8)) {
    const u = new URL("https://commons.wikimedia.org/w/api.php");
    Object.entries({ action: "query", format: "json", generator: "categorymembers", gcmtitle: cat, gcmtype: "file", gcmlimit: "200",
      prop: "imageinfo", iiprop: "url|extmetadata|size", iiurlwidth: "512" }).forEach(([k, v]) => u.searchParams.set(k, v));
    const r = await fetch(u, { headers: UA });
    if (!r.ok) continue;
    for (const pg of Object.values((await r.json()).query?.pages ?? {}) as any[]) {
      const i = pg.imageinfo?.[0];
      const lic = String(i?.extmetadata?.LicenseShortName?.value ?? "");
      if (!i?.thumburl || !/^(public domain|cc0|pd)/i.test(lic)) continue;
      if ((i.width ?? 0) < 400 || Math.abs((i.width ?? 1) / (i.height ?? 1) - 1) > 0.25) continue;
      urls.add(i.thumburl);
    }
  }
  // Bereits vergebene Bilder nicht doppelt nutzen (Dateiname = Kennung der Quelle)
  const { data: files } = await db.storage.from("avatars").list("demo-faces", { limit: 1000 });
  const have = new Set((files ?? []).map((f: any) => String(f.name).split(".")[0]));
  return [...urls].filter((u) => !have.has(key(u))).sort(() => Math.random() - 0.5);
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
  // Belal 13.12.: alle Bots mit echt wirkendem Foto (vorher nur die Hälfte).
  const half = bots ?? [];
  const todo = half.filter((b: any) => !String(b.avatar_url ?? "").includes("/avatars/demo-faces/"));
  if (!todo.length) return { offen: 0, half: half.length };
  const g = await ask([{ type: "text", text: `Welches Geschlecht verbindet man üblicherweise mit diesen Vornamen? x = unklar.\n${todo.map((b: any, i: number) => `${i}: ${b.display_name}`).join("\n")}` }], genderSchema);
  const want = todo.map((b: any, i: number) => ({ ...b, gender: g.people?.find((p: any) => p.i === i)?.gender ?? "x", age: b.persona?.age ?? 30 }));
  const log: string[] = [];
  const pool = await commonsFaces(db);
  log.push(`Commons-KI-Gesichter: ${pool.length}`);
  // Schon vorhandene Gesichter (eTag = MD5 des Inhalts), damit kein Gesicht doppelt vorkommt
  const seen = new Set<string>();
  const { data: files } = await db.storage.from("avatars").list("demo-faces", { limit: 1000 });
  for (const f of files ?? []) { const e = String(f.metadata?.eTag ?? "").replace(/"/g, ""); if (e) seen.add(e); }
  let done = 0;
  for (let round = 0; round < 8 && done < max; round++) {
    // 5 frische Gesichter holen und von Claude prüfen lassen
    const imgs: { buf: ArrayBuffer; type: string; src: string }[] = [];
    for (let k = 0; k < 5; k++) {
      const r = await fetch(`https://thispersondoesnotexist.com/?${crypto.randomUUID()}`, { headers: { "User-Agent": "Mozilla/5.0 (locl-demo)" } });
      if (r.ok && (r.headers.get("content-type") ?? "").includes("image")) imgs.push({ buf: await r.arrayBuffer(), type: "image/jpeg", src: crypto.randomUUID() });
      else {
        {
          const body = r.ok ? (await r.text()).replace(/\s+/g, " ") : "";
          // Seite liefert inzwischen HTML: Bild-Adresse darin suchen
          const m = body.match(/<img[^>]+src="([^"]+)"/i) ?? body.match(/(https?:[^"' ]+\.(?:jpe?g|webp|png))/i);
          const src = m ? new URL(m[1], "https://thispersondoesnotexist.com/").toString() : "";
          const r2 = src.startsWith("data:") ? null : src ? await fetch(src, { headers: { "User-Agent": "Mozilla/5.0 (locl-demo)" } }) : null;
          if (r2?.ok && (r2.headers.get("content-type") ?? "").includes("image")) { imgs.push({ buf: await r2.arrayBuffer(), type: "image/jpeg", src: crypto.randomUUID() }); continue; }
          if (src.startsWith("data:image/jpeg;base64,")) { imgs.push({ buf: Uint8Array.from(atob(src.slice(23)), (c) => c.charCodeAt(0)).buffer, type: "image/jpeg", src: crypto.randomUUID() }); continue; }
          if (k === 0) log.push(`thispersondoesnotexist: HTTP ${r.status} ${r.headers.get("content-type")} ${body.slice(0, 300)}`);
        }
        break;
      }
      await new Promise((ok) => setTimeout(ok, 1500));
    }
    const n1 = imgs.length;
    // Zweite Quelle: this-person-does-not-exist.com (StyleGAN, Geschlecht/Alter wählbar)
    const BROWSER = { "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", "Accept": "*/*" };
    const isJpeg = (b: ArrayBuffer) => { const u = new Uint8Array(b); return u.length > 20000 && u[0] === 0xff && u[1] === 0xd8; };
    const open = want.filter((b: any) => !b.got);
    for (let k = 0; imgs.length < 5 && k < open.length && k < 5; k++) {
      const b = open[(round * 5 + k) % open.length];
      const gender = b.gender === "f" ? "female" : b.gender === "m" ? "male" : "all";
      const age = b.age < 26 ? "19-25" : b.age < 36 ? "26-35" : "35-50";
      try {
        const r = await fetch(`https://this-person-does-not-exist.com/new?time=${Date.now()}&gender=${gender}&age=${age}&etnic=all`, { headers: BROWSER });
        const j = r.ok ? await r.json().catch(() => null) : null;
        if (!j?.src) { if (round === 0 && k === 0) log.push(`tpdne2: HTTP ${r.status}`); break; }
        const ir = await fetch(`https://this-person-does-not-exist.com${j.src}`, { headers: BROWSER });
        const buf = await ir.arrayBuffer();
        if (ir.ok && isJpeg(buf)) imgs.push({ buf, type: "image/jpeg", src: j.src });
        else if (round === 0 && k === 0) log.push(`tpdne2 Bild: HTTP ${ir.status} ${buf.byteLength}`);
      } catch (e) { if (round === 0 && k === 0) log.push(`tpdne2: ${e}`); break; }
    }
    const n2 = imgs.length - n1;
    // Ersatz: KI-generierte Gesichter auf Wikimedia Commons (gemeinfrei, keine echten Personen)
    while (imgs.length < 5 && pool.length) {
      const url = pool.shift()!;
      const r = await fetch(url, { headers: UA });
      const type = (r.headers.get("content-type") ?? "").split(";")[0];
      if (r.ok && /^image\/(jpeg|png|webp)$/.test(type)) imgs.push({ buf: await r.arrayBuffer(), type, src: url });
    }
    for (let i = imgs.length - 1; i >= 0; i--) {
      const h = await md5(imgs[i].buf);
      if (seen.has(h)) imgs.splice(i, 1); else seen.add(h);
    }
    if (!imgs.length) { log.push(`Runde ${round}: nur doppelte Bilder`); await new Promise((ok) => setTimeout(ok, 2500)); continue; }
    const c = await ask([
      ...imgs.map((im) => ({ type: "image", source: { type: "base64", media_type: im.type, data: b64(im.buf) } })),
      { type: "text", text: `Das sind ${imgs.length} KI-generierte Porträts (Index 0 bis ${imgs.length - 1}, in Reihenfolge) für Test-Profile. Schätze je Geschlecht und Alter. ${RULE} why = ganz kurzer Grund (max. 8 Wörter).` },
    ], faceSchema);
    log.push(`Runde ${round}: tpdne ${n1}, tpdne2 ${n2}, commons ${imgs.length - n1 - n2}, ok ${(c.faces ?? []).filter((f: any) => f.usable).map((f: any) => `${f.i}:${f.gender}${f.age}`).join(" ")} | nein: ${(c.faces ?? []).filter((f: any) => !f.usable).map((f: any) => `${f.gender}${f.age} ${String(f.why).slice(0, 60)}`).join("; ")}`);
    for (const f of c.faces ?? []) {
      const im = imgs[f.i];
      if (!im || !f.usable || done >= max) continue;
      const bot = want.find((b: any) => !b.got && (b.gender === f.gender || b.gender === "x") && Math.abs(b.age - f.age) <= 10);
      if (!bot) continue;
      const path = `demo-faces/${key(im.src)}.${im.type.split("/")[1].replace("jpeg", "jpg")}`;
      const up = await db.storage.from("avatars").upload(path, im.buf, { contentType: im.type, upsert: true });
      if (up.error) { log.push(`Upload: ${up.error.message}`); continue; }
      const { data: pub } = db.storage.from("avatars").getPublicUrl(path);
      await db.from("profiles").update({ avatar_url: `${pub.publicUrl}?v=${Date.now()}` }).eq("id", bot.id);
      bot.got = true; done++;
    }
  }
  return { neu: done, offen: want.filter((b: any) => !b.got).length, log };
}

/** Prüft alle vergebenen Fotos noch einmal streng; unpassende werden wieder zum gezeichneten Avatar. */
export async function faceCheck(db: any) {
  const { data: bots } = await db.from("profiles").select("id, username, display_name, avatar_url").eq("is_demo", true).like("avatar_url", "%/avatars/demo-faces/%");
  const out: string[] = [];
  for (let k = 0; k < (bots ?? []).length; k += 6) {
    const batch = bots.slice(k, k + 6);
    const imgs: any[] = [];
    for (const b of batch) {
      const r = await fetch(b.avatar_url);
      const type = (r.headers.get("content-type") ?? "image/jpeg").split(";")[0];
      imgs.push(r.ok ? { type: "image", source: { type: "base64", media_type: type, data: b64(await r.arrayBuffer()) } } : null);
    }
    const c = await ask([...imgs.filter(Boolean), { type: "text", text: `${imgs.filter(Boolean).length} Profilbilder (Index in Reihenfolge ab 0). Schätze je Geschlecht und Alter. ${RULE}` }], faceSchema);
    const present = batch.filter((_: any, i: number) => imgs[i]);
    for (const f of c.faces ?? []) {
      const b = present[f.i];
      if (!b || f.usable) continue;
      await db.from("profiles").update({ avatar_url: `https://api.dicebear.com/9.x/notionists/png?seed=${b.username}&size=256` }).eq("id", b.id);
      out.push(b.display_name);
    }
  }
  return { geprueft: (bots ?? []).length, ersetzt: out };
}
