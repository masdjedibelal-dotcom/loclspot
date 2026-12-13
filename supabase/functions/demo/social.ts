// Demo "soziales Leben": mehr Bots, Gruppen mit Chats, DMs, Freundschaften.
// Texte schreibt Claude (claude-opus-5-5, effort low). Alles bleibt als Demo markiert.
import { VOICE } from "./style.ts";
import Anthropic from "npm:@anthropic-ai/sdk";

const FIRST = ["Anna","Lukas","Sarah","Leon","Julia","Paul","Laura","Finn","Lea","Elias","Hannah","Noah","Marie","Jonas","Emma","Felix","Mia","Luis","Sophia","Tim","Clara","Moritz","Lina","David","Amelie","Niklas","Selin","Yusuf","Elena","Matteo","Zoe","Can","Ida","Jakob","Nora","Emil","Lara","Ben"];
const NICK = ["isar","west","nachteule","radl","kaffee","boulder","haidhausen","schwabing","giesing","sendling","maxvorstadt","au","neuhausen","pasing","bogenhausen","laeuft","brunch","outdoor","kunst","foodie"];
const VIBES: [string, string[]][] = [
  ["Neu in der Stadt und offen für alles.", ["Neue Leute", "Essen", "Bars"]],
  ["Lauf-Runden an der Isar, danach Kaffee.", ["Laufen", "Kaffee", "Draußen"]],
  ["Boulder, Bier, gute Gespräche.", ["Bouldern", "Biergarten", "Sport"]],
  ["Immer auf der Suche nach dem nächsten Brunch.", ["Brunch", "Kaffee", "Flohmärkte"]],
  ["Spieleabende und Pubquiz.", ["Spiele", "Bars", "Neue Leute"]],
  ["Wochenende = Berge, unter der Woche = Stadt.", ["Wandern", "Draußen", "Sport"]],
  ["Kunst, Kino, kleine Bars.", ["Kultur", "Kino", "Bars"]],
  ["Koche gern, esse lieber auswärts.", ["Essen", "Wein", "Märkte"]],
  ["Fotografiere die Stadt.", ["Fotos", "Rooftops", "Draußen"]],
  ["Tanzen bis die Sonne aufgeht.", ["Musik", "Clubs", "Bars"]],
];

export function extraBots(n = 38) {
  const out = [];
  for (let i = 0; i < n; i++) {
    const first = FIRST[i % FIRST.length];
    const nick = NICK[(i * 7) % NICK.length];
    const [bio, interests] = VIBES[(i * 3) % VIBES.length];
    out.push({ username: `${first.toLowerCase()}.${nick}`, name: first, bio, interests });
  }
  return out;
}

export const GROUPS = [
  { name: "Neu in München", about: "Für alle, die gerade hergezogen sind. Wir treffen uns jede Woche irgendwo neu.", vibe: "Neuzugezogene, die Anschluss suchen" },
  { name: "Isar Runners", about: "Dienstag und Donnerstag 19 Uhr Laufrunde, danach was trinken.", vibe: "Laufgruppe, locker, motivierend" },
  { name: "Brunch Club", about: "Jeden Sonntag ein neues Café. Wer kommt mit?", vibe: "Brunch-Fans, Café-Tipps, Sonntag" },
  { name: "Afterwork Drinks", about: "Feierabend, erster Drink, neue Leute. Spontan und ohne Druck.", vibe: "Berufstätige 25-40, spontane Bar-Treffen" },
  { name: "Boulder & Bier", about: "Bouldern im Westen, danach Biergarten.", vibe: "Kletterhalle, danach Bier" },
  { name: "Spieleabend Glockenbach", about: "Brettspiele, Pubquiz, Karaoke. Alleine kommen ausdrücklich erwünscht.", vibe: "Spieleabende, Pubquiz, Leute kennenlernen" },
  { name: "Wochenend-Abenteuer", about: "Berge, Seen, Radtouren. Wir fahren gemeinsam raus.", vibe: "Ausflüge, Wandern, Seen, Fahrgemeinschaften" },
  { name: "Kultur & Kino", about: "Ausstellungen, Kino, Lesungen. Danach reden wir drüber.", vibe: "Museen, Kino, Diskussionen" },
];

const client = () => new Anthropic();

async function claudeJson(prompt: string, schema: any, maxTokens = 3000): Promise<any | null> {
  if (!Deno.env.get("ANTHROPIC_API_KEY")) return null;
  try {
    const res = await client().messages.create({
      model: "claude-opus-5-5",
      max_tokens: maxTokens,
      system: "Du schreibst realistische, kurze Chat-Nachrichten auf Deutsch für eine Test-Umgebung einer Social-App in München. Locker, wie echte Leute in WhatsApp-Gruppen: kurze Sätze, ab und zu Emojis, Umgangssprache, Tippfehler selten. Keine echten Personen, keine Werbung, nichts Anstößiges.\n\n" + VOICE,
      output_config: { effort: "low", format: { type: "json_schema", schema } },
      messages: [{ role: "user", content: prompt }],
    } as any);
    if (res.stop_reason === "refusal") return null;
    const t = res.content.find((b: any) => b.type === "text") as any;
    return JSON.parse(t?.text ?? "null");
  } catch (e) {
    console.error("claude", e);
    return null;
  }
}

const chatSchema = {
  type: "object",
  properties: { messages: { type: "array", items: {
    type: "object",
    properties: { who: { type: "integer" }, text: { type: "string" } },
    required: ["who", "text"], additionalProperties: false,
  } } },
  required: ["messages"], additionalProperties: false,
};

/** Erzeugt Gruppen-Nachrichten. who = Index in names. */
export async function groupChatter(group: { name: string; vibe: string }, names: string[], count: number, recent: string[], places: string[]) {
  const p = `Gruppe "${group.name}" (${group.vibe}). Mitglieder (Index: Name): ${names.map((n, i) => `${i}: ${n}`).join(", ")}.
Bisheriger Verlauf (neueste zuletzt):\n${recent.slice(-12).join("\n") || "(leer)"}
Echte Orte, die erwähnt werden dürfen: ${places.slice(0, 12).join(", ")}.
Uhrzeit jetzt: ${new Date().toLocaleString("de-DE", { timeZone: "Europe/Berlin", weekday: "short", hour: "2-digit", minute: "2-digit" })}.
Schreib die nächsten ${count} Nachrichten, die natürlich anschließen (Pläne machen, Treffpunkt, wer kommt mit, Fotos-Hinweis, Smalltalk). Verschiedene Leute, jede Nachricht höchstens 140 Zeichen, unterschiedlich lang (viele nur 3-8 Wörter). Nicht jede Nachricht reagiert auf die vorige, keine Wiederholung von Formulierungen aus dem Verlauf.`;
  const r = await claudeJson(p, chatSchema);
  return (r?.messages ?? []).filter((m: any) => names[m.who] && m.text).slice(0, count);
}

const replySchema = { type: "object", properties: { reply: { type: "string" } }, required: ["reply"], additionalProperties: false };

/** Antwort eines Bots auf eine DM. */
export async function dmReply(bot: { name: string; bio: string }, history: { mine: boolean; text: string }[]) {
  const p = `Du bist ${bot.name} (${bot.bio}), Nutzer einer App, um in München Leute zu treffen und Spots zu entdecken.
Unterhaltung (du = "${bot.name}", andere Person = "Gegenüber"):
${history.slice(-10).map((m) => `${m.mine ? bot.name : "Gegenüber"}: ${m.text}`).join("\n")}
Antworte als ${bot.name} freundlich und kurz (höchstens 200 Zeichen), gern mit einem konkreten Vorschlag für ein Treffen an einem echten Münchner Ort.`;
  const r = await claudeJson(p, replySchema, 800);
  return typeof r?.reply === "string" ? r.reply.slice(0, 400) : null;
}

export const OPENERS = [
  "Hey 👋 hab gesehen, du bist auch neu hier. Wie gefällt dir München bisher?",
  "Hi! Bist du am Wochenende auch beim Brunch Club dabei?",
  "Servus! Du warst doch auch schon im Bellevue di Monaco, oder? Lust auf nen Kaffee diese Woche?",
  "Hey, wir gehen morgen Abend bouldern, magst mitkommen?",
];
