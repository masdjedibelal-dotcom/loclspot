// Team-Mail bei neuer Meldung (reports) oder neuem Feedback, über Resend.
// Aufruf nur von Datenbank-Triggern (public.mail_enqueue), geprüft über x-push-secret
// (gleiche Prüfung wie push-dispatch: RPC push_hook_ok).
// Secrets: RESEND_API_KEY, TEAM_EMAIL (Empfänger, mehrere mit Komma), MAIL_FROM (optional).
import { createClient } from "npm:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const FROM = Deno.env.get("MAIL_FROM") ?? "dale <hallo@daleapp.de>";
const ADMIN_URL = Deno.env.get("ADMIN_URL") ?? "";

const esc = (s: unknown) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]!));

async function sendMail(to: string[], subject: string, html: string, text: string, replyTo?: string) {
  const key = Deno.env.get("RESEND_API_KEY");
  if (!key || !to.length) return { skipped: true };
  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from: FROM, to, subject, html, text, ...(replyTo ? { reply_to: replyTo } : {}) }),
  });
  if (!r.ok) console.error("resend", r.status, await r.text());
  return { ok: r.ok };
}

async function who(id: string | null | undefined) {
  if (!id) return "unbekannt";
  const { data } = await db.from("profiles").select("username, display_name").eq("id", id).maybeSingle();
  return data ? `${data.display_name ?? ""} (@${data.username ?? id.slice(0, 8)})`.trim() : id.slice(0, 8);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("nur POST", { status: 405 });
  const { data: ok } = await db.rpc("push_hook_ok", { s: req.headers.get("x-push-secret") ?? "" });
  if (ok !== true) return new Response("nein", { status: 401 });
  const to = (Deno.env.get("TEAM_EMAIL") ?? "").split(",").map((s) => s.trim()).filter(Boolean);
  const { type, record: r } = await req.json();
  const link = ADMIN_URL ? `<p><a href="${esc(ADMIN_URL)}">Im Dashboard öffnen</a></p>` : "";

  if (type === "reports") {
    const by = await who(r.reporter_id);
    const subject = `Neue Meldung: ${r.target_type} (bitte binnen 24 h prüfen)`;
    const text = `Neue Meldung in dale\n\nArt: ${r.target_type}\nID: ${r.target_id}\nGrund: ${r.reason ?? "-"}\nGemeldet von: ${by}\nZeit: ${r.created_at}\n\nApple verlangt eine Reaktion binnen 24 Stunden.${ADMIN_URL ? `\n\n${ADMIN_URL}` : ""}`;
    const html = `<h2>Neue Meldung in dale</h2><p><b>Art:</b> ${esc(r.target_type)}<br><b>ID:</b> ${esc(r.target_id)}<br><b>Grund:</b> ${esc(r.reason ?? "-")}<br><b>Gemeldet von:</b> ${esc(by)}<br><b>Zeit:</b> ${esc(r.created_at)}</p><p>Apple verlangt eine Reaktion binnen 24 Stunden.</p>${link}`;
    return Response.json(await sendMail(to, subject, html, text));
  }
  if (type === "feedback") {
    const by = await who(r.user_id);
    const subject = `Feedback: ${r.topic ?? "allgemein"}`;
    const text = `Neues Feedback in dale\n\nThema: ${r.topic ?? "-"}\nVon: ${by}\nApp: ${r.app_version ?? "-"} · ${r.device ?? "-"}\n\n${r.body ?? ""}`;
    const html = `<h2>Neues Feedback in dale</h2><p><b>Thema:</b> ${esc(r.topic ?? "-")}<br><b>Von:</b> ${esc(by)}<br><b>App:</b> ${esc(r.app_version ?? "-")} · ${esc(r.device ?? "-")}</p><blockquote style="white-space:pre-wrap">${esc(r.body)}</blockquote>${link}`;
    return Response.json(await sendMail(to, subject, html, text));
  }
  return Response.json({ skipped: type });
});
