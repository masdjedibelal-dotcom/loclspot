// Eingehende Mails an @daleapp.de (Resend Receiving, Webhook "email.received").
// Prüft die Svix-Signatur (Secret RESEND_WEBHOOK_SECRET, beginnt mit whsec_),
// holt Text/HTML über die Resend-API (RESEND_API_KEY) und speichert in public.support_inbox.
// Danach optional ein kurzer Hinweis an TEAM_EMAIL (nur Adressen außerhalb von daleapp.de, sonst Schleife).
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const OWN = "daleapp.de";
const FROM = Deno.env.get("MAIL_FROM") ?? "dale <hallo@daleapp.de>";

function b64(bytes: ArrayBuffer) {
  let s = "";
  for (const b of new Uint8Array(bytes)) s += String.fromCharCode(b);
  return btoa(s);
}

async function verify(req: Request, body: string): Promise<boolean> {
  const secret = Deno.env.get("RESEND_WEBHOOK_SECRET");
  const id = req.headers.get("svix-id"), ts = req.headers.get("svix-timestamp"), sig = req.headers.get("svix-signature");
  if (!secret || !id || !ts || !sig) return false;
  if (Math.abs(Date.now() / 1000 - Number(ts)) > 300) return false;
  const raw = Uint8Array.from(atob(secret.replace(/^whsec_/, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("raw", raw, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = b64(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${id}.${ts}.${body}`)));
  return sig.split(" ").some((p) => p.split(",")[1] === mac);
}

const esc = (s: unknown) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("nur POST", { status: 405 });
  const body = await req.text();
  if (!(await verify(req, body))) return new Response("Signatur ungültig", { status: 401 });
  const evt = JSON.parse(body);
  if (evt.type !== "email.received") return Response.json({ skipped: evt.type });
  const d = evt.data ?? {};
  const key = Deno.env.get("RESEND_API_KEY");

  let full: Record<string, unknown> = {};
  if (key && d.email_id) {
    const r = await fetch(`https://api.resend.com/emails/receiving/${d.email_id}`, { headers: { Authorization: `Bearer ${key}` } });
    if (r.ok) full = await r.json(); else console.error("resend get", r.status, await r.text());
  }
  const row = {
    resend_id: d.email_id,
    from_addr: String(full.from ?? d.from ?? ""),
    to_addrs: (full.to ?? d.to ?? []) as string[],
    cc_addrs: (full.cc ?? d.cc ?? []) as string[],
    subject: (full.subject ?? d.subject ?? null) as string | null,
    body_text: (full.text ?? null) as string | null,
    body_html: (full.html ?? null) as string | null,
    attachments: d.attachments ?? [],
    message_id: d.message_id ?? null,
    received_at: d.created_at ?? new Date().toISOString(),
  };
  const { error } = await db.from("support_inbox").upsert(row, { onConflict: "resend_id", ignoreDuplicates: true });
  if (error) {
    console.error("insert", error.message);
    return new Response("Fehler", { status: 500 }); // Resend versucht es erneut
  }

  const team = (Deno.env.get("TEAM_EMAIL") ?? "").split(",").map((s) => s.trim()).filter((a) => a && !a.toLowerCase().endsWith("@" + OWN));
  if (key && team.length && !row.from_addr.toLowerCase().includes("@" + OWN)) {
    const preview = String(row.body_text ?? "").slice(0, 600);
    await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        from: FROM, to: team, reply_to: row.from_addr,
        subject: `Neue Mail an ${row.to_addrs.join(", ")}: ${row.subject ?? "(ohne Betreff)"}`,
        text: `Von: ${row.from_addr}\nAn: ${row.to_addrs.join(", ")}\n\n${preview}\n\nDie ganze Mail steht im Dashboard unter Postfach.`,
        html: `<p><b>Von:</b> ${esc(row.from_addr)}<br><b>An:</b> ${esc(row.to_addrs.join(", "))}</p><blockquote style="white-space:pre-wrap">${esc(preview)}</blockquote><p>Die ganze Mail steht im Dashboard unter Postfach.</p>`,
      }),
    }).catch((e) => console.error("notice", e));
  }
  return Response.json({ ok: true });
});
