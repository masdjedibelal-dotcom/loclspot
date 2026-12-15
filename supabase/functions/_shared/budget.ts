// Globales Kostenbudget für Google Places und Claude (Belal 14.12.).
//
// meter(db) legt sich einmal pro Isolate um globalThis.fetch und verbucht jeden
// bezahlten Aufruf an places.googleapis.com und api.anthropic.com mit seinem
// geschätzten Preis in spend_log (Cent, Listenpreis ohne Freikontingent).
// Funktionen fragen vorher budget(db) und schalten bei "soft"/"hard" Extras ab,
// statt Fehler zu liefern. Deckel stehen in der Tabelle spend_budget.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export type Level = "ok" | "soft" | "hard";
export type Budget = { google: Level; claude: Level };

/** Aktueller Zustand. Wenn die Abfrage scheitert: "ok" (guard.ts lehnt bei
 * kaputter Datenbank ohnehin ab, und die Messung läuft weiter). */
export async function budget(db: SupabaseClient): Promise<Budget> {
  const { data, error } = await db.rpc("spend_state");
  if (error) console.error("spend_state", error.message);
  const s = (data ?? {}) as Record<string, Level>;
  return { google: s.google ?? "ok", claude: s.claude ?? "ok" };
}

// ---------- Preise (USD pro Aufruf, in Cent; Stand Dez. 2026) ----------
// https://developers.google.com/maps/billing-and-pricing/pricing
const ENTERPRISE = /rating|userRatingCount|OpeningHours|websiteUri|PhoneNumber|priceLevel|priceRange/;
const ATMOSPHERE = /editorialSummary|reservable|reviews|servesBreakfast|outdoorSeating|allowsDogs|goodForGroups|liveMusic/;
const PRO = /displayName|photos|primaryType|types|businessStatus|googleMapsUri|accessibility|utcOffset/;

export function googleCost(url: URL, method: string, mask: string): { sku: string; cents: number } | null {
  const p = url.pathname;
  if (p.endsWith("/media")) return { sku: "photo", cents: 0.7 };
  if (p.includes("places:searchText") || p.includes("places:searchNearby")) {
    const kind = p.includes("Nearby") ? "nearby" : "text";
    const fields = mask.replace(/places\.id|nextPageToken|,/g, "").trim();
    if (kind === "text" && !fields) return { sku: "text-ids", cents: 0 };
    if (ATMOSPHERE.test(mask)) return { sku: `${kind}-atmosphere`, cents: 4.0 };
    if (ENTERPRISE.test(mask)) return { sku: `${kind}-enterprise`, cents: 3.5 };
    return { sku: `${kind}-pro`, cents: 3.2 };
  }
  if (method === "GET" && p.startsWith("/v1/places/")) {
    if (ATMOSPHERE.test(mask)) return { sku: "details-atmosphere", cents: 2.5 };
    if (ENTERPRISE.test(mask)) return { sku: "details-enterprise", cents: 2.0 };
    if (PRO.test(mask)) return { sku: "details-pro", cents: 1.7 };
    if (mask.replace(/\bid\b|,/g, "").trim()) return { sku: "details-essentials", cents: 0.5 };
    return { sku: "details-ids", cents: 0 };
  }
  return null;
}

// https://platform.claude.com/docs/en/about-claude/pricing (USD pro Mio. Tokens)
export function claudeCents(model: string, usage: any): number {
  const [inP, outP] = /haiku/.test(model) ? [0.1, 0.5] : /sonnet/.test(model) ? [2, 10] : [4, 20];
  const input = (usage?.input_tokens ?? 0) + (usage?.cache_creation_input_tokens ?? 0) * 1.25 +
    (usage?.cache_read_input_tokens ?? 0) * 0.1;
  return (input * inP + (usage?.output_tokens ?? 0) * outP) / 1e4;
}

// ---------- Messung ----------
const pending = new Map<string, { bucket: string; sku: string; calls: number; cents: number }>();
let installed = false;
let meterDb: SupabaseClient | null = null;

function add(bucket: string, sku: string, cents: number) {
  const k = `${bucket}|${sku}`;
  const e = pending.get(k) ?? { bucket, sku, calls: 0, cents: 0 };
  e.calls++;
  e.cents += cents;
  pending.set(k, e);
}

/** Einmal pro Funktion aufrufen (vor dem ersten bezahlten fetch). */
export function meter(db: SupabaseClient) {
  meterDb = db;
  if (installed) return;
  installed = true;
  const orig = globalThis.fetch.bind(globalThis);
  globalThis.fetch = async (input: RequestInfo | URL, init?: RequestInit) => {
    const res = await orig(input, init);
    try {
      const url = new URL(typeof input === "string" ? input : input instanceof URL ? input.href : input.url);
      if (url.hostname === "places.googleapis.com" && res.ok) {
        const h = new Headers(init?.headers ?? (input instanceof Request ? input.headers : undefined));
        const method = (init?.method ?? (input instanceof Request ? input.method : "GET")).toUpperCase();
        const c = googleCost(url, method, h.get("X-Goog-FieldMask") ?? url.searchParams.get("fields") ?? "");
        if (c) add("google", c.sku, c.cents);
      } else if (url.hostname === "api.anthropic.com" && url.pathname.endsWith("/messages") && res.ok) {
        const j = await res.clone().json().catch(() => null);
        if (j?.usage) add("claude", String(j.model ?? "claude"), claudeCents(String(j.model ?? ""), j.usage));
      }
    } catch (e) {
      console.error("meter", e);
    }
    return res;
  };
}

/** Gesammelte Kosten in die Datenbank schreiben (am Ende jeder Anfrage). */
export async function flush() {
  if (!meterDb || !pending.size) return;
  const rows = [...pending.values()];
  pending.clear();
  await Promise.all(rows.map((r) =>
    meterDb!.rpc("spend_add", { p_bucket: r.bucket, p_sku: r.sku, p_calls: r.calls, p_cents: r.cents })
      .then(({ error }) => { if (error) console.error("spend_add", error.message); })
  ));
}
