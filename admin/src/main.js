import { createClient } from "@supabase/supabase-js";
import { h, toast, num, dt, ago, person, confirmBox, drawer, bars, toLocalInput, fromLocalInput } from "./ui.js";

const sb = createClient(__SUPABASE_URL__, __SUPABASE_KEY__, { auth: { persistSession: true, detectSessionInUrl: true, flowType: "pkce" } });
const app = document.getElementById("app");
let me = null;

// ---------- Schnittstelle ----------
async function api(action, body = {}) {
  const { data, error } = await sb.functions.invoke("admin", { body: { action, ...body } });
  if (error) {
    let msg = error.message;
    try { msg = (await error.context.json()).error || msg; } catch { /* egal */ }
    if (error.context?.status === 401) { await sb.auth.signOut(); start(); }
    throw new Error(msg);
  }
  return data;
}
async function run(fn, okMsg) {
  try { const r = await fn(); if (okMsg) toast(okMsg); return r; }
  catch (e) { toast(e.message || String(e), true); return null; }
}
const fn = async (name, body) => {
  const { data, error } = await sb.functions.invoke(name, { body });
  if (error) throw new Error(error.message);
  return data;
};

// Spot-Namen live von Google (über die App-Funktion place-details), gemerkt pro Sitzung.
const placeCache = new Map();
async function placeNames(googleIds) {
  const need = [...new Set(googleIds.filter((id) => id && !placeCache.has(id)))];
  for (let i = 0; i < need.length; i += 20) {
    try {
      const r = await fn("place-details", { ids: need.slice(i, i + 20), level: "card" });
      for (const p of r.places ?? []) placeCache.set(p.id, p);
    } catch { /* Namen fehlen dann */ }
  }
  return placeCache;
}

// ---------- Login ----------
function loginView(msg) {
  let email = "";
  const err = h("p", { class: "err" }, msg || "");
  const box = h("div", { class: "card stack" });
  const step1 = () => {
    const inp = h("input", { type: "email", placeholder: "deine@email.de", autocomplete: "email", value: email });
    const go = async (e) => {
      e.preventDefault();
      email = inp.value.trim();
      if (!email) return;
      err.textContent = "";
      const { error } = await sb.auth.signInWithOtp({ email, options: { shouldCreateUser: false, emailRedirectTo: location.origin } });
      if (error) { err.textContent = error.message.includes("Signups") ? "Für diese Adresse gibt es kein Konto." : error.message; return; }
      step2();
    };
    box.replaceChildren(h("div", { class: "logo" }, "d"), h("h1", {}, "dale Admin"),
      h("p", { class: "muted" }, "Melde dich mit der E-Mail-Adresse deines dale-Kontos an. Du bekommst einen Code."),
      h("form", { class: "stack", onsubmit: go }, inp, h("button", { class: "primary", type: "submit" }, "Code schicken")), err);
    inp.focus();
  };
  const step2 = () => {
    const inp = h("input", { inputmode: "numeric", autocomplete: "one-time-code", placeholder: "Code aus der E-Mail" });
    const go = async (e) => {
      e.preventDefault();
      const { error } = await sb.auth.verifyOtp({ email, token: inp.value.trim(), type: "email" });
      if (error) { err.textContent = "Der Code passt nicht oder ist abgelaufen."; return; }
      start();
    };
    box.replaceChildren(h("div", { class: "logo" }, "d"), h("h1", {}, "Code eingeben"),
      h("p", { class: "muted" }, `Wir haben eine E-Mail an ${email} geschickt. Gib den Code ein oder tippe auf den Link in der E-Mail.`),
      h("form", { class: "stack", onsubmit: go }, inp, h("button", { class: "primary", type: "submit" }, "Anmelden")),
      h("button", { class: "ghost", onclick: step1 }, "Andere Adresse"), err);
    inp.focus();
  };
  step1();
  app.replaceChildren(h("div", { class: "login" }, box));
}

async function start() {
  const { data } = await sb.auth.getSession();
  if (!data.session) return loginView();
  try {
    me = await api("me");
  } catch (e) {
    await sb.auth.signOut();
    return loginView(e.message === "Kein Admin-Zugang" ? "Dieses Konto hat keinen Admin-Zugang." : e.message);
  }
  window.addEventListener("hashchange", route);
  route();
}

// ---------- Rahmen und Navigation ----------
const NAV = [
  ["uebersicht", "Übersicht"], ["moderation", "Moderation"], ["nutzer", "Nutzer"],
  ["aktivitaeten", "Aktivitäten"], ["gruppen", "Gruppen"], ["listen", "Listen"], ["events", "Events"],
  ["redaktion", "Redaktion"], ["postfach", "Postfach"], ["warteliste", "Warteliste"], ["feedback", "Feedback"], ["protokoll", "Protokoll"],
];
let openReports = null;
let inboxNew = null;
function shell(active, content) {
  const nav = h("nav", { class: "nav" }, NAV.map(([k, label]) =>
    h("a", { href: `#/${k}`, class: k === active ? "on" : null }, label,
      k === "moderation" && openReports ? h("span", { class: "badge beere" }, openReports) : null,
      k === "postfach" && inboxNew ? h("span", { class: "badge beere" }, inboxNew) : null)));
  app.replaceChildren(h("div", { class: "shell" },
    h("aside", { class: "side" },
      h("div", { class: "brand" }, h("div", { class: "logo" }, "d"), h("b", {}, "dale Admin")),
      nav,
      h("div", { class: "who" }, me?.me?.display_name || me?.email || "", h("br"),
        h("a", { href: "#", onclick: async (e) => { e.preventDefault(); await sb.auth.signOut(); location.hash = ""; location.reload(); } }, "Abmelden"))),
    h("main", { class: "main" }, content)));
}
function head(title, sub, ...right) {
  return h("div", { class: "head" }, h("div", {}, h("h1", {}, title), sub ? h("p", {}, sub) : null), h("span", { class: "spacer" }), ...right);
}

async function route() {
  document.querySelectorAll(".tip").forEach((t) => t.remove());
  const [page, id] = location.hash.replace(/^#\/?/, "").split("/");
  const content = h("div", {}, h("p", { class: "muted" }, "Lädt …"));
  shell(page || "uebersicht", content);
  const views = { uebersicht: overview, moderation, nutzer: id ? userPage : usersPage, gruppen: (el) => entityPage("groups", el),
    listen: (el) => entityPage("lists", el), events: (el) => entityPage("events", el), aktivitaeten: (el) => entityPage("meetups", el),
    redaktion: teamPage, postfach: inboxPage, warteliste: waitlistPage, feedback: feedbackPage, protokoll: logPage };
  try {
    await (views[page] || overview)(content, id);
  } catch (e) {
    content.replaceChildren(h("p", { class: "err" }, e.message));
  }
}

// ---------- Übersicht ----------
function tile(k, v, sub, alarm) {
  return h("div", { class: "tile" + (alarm ? " alarm" : "") }, h("div", { class: "k" }, k), h("div", { class: "v" }, v), sub ? h("div", { class: "s" }, sub) : null);
}
async function overview(el) {
  const st = await api("stats");
  openReports = st.moderation.open_reports;
  inboxNew = st.moderation.inbox_new;
  const u = st.users, c = st.content, m = st.moderation;
  const oldestH = m.oldest_open ? (Date.now() - Date.parse(m.oldest_open)) / 3600000 : 0;
  const sum = (a) => a.reduce((x, y) => x + y, 0);
  const chart = (key, label, title) => h("div", { class: "card chart" },
    h("h3", {}, title), h("div", { class: "big" }, num(sum(st.series[key]))), h("div", { class: "muted small" }, "letzte 30 Tage"),
    bars(st.days, st.series[key], label));
  const f = st.funnel;
  const fStep = (label, n, of) => h("div", { class: "step" }, h("span", {}, label),
    h("div", { class: "barbg" }, h("div", { class: "barfill", style: { width: `${of ? Math.max(1, (n / of) * 100) : 0}%` } })),
    h("b", {}, `${num(n)} `, h("span", { class: "muted small" }, of ? `${Math.round((n / of) * 100)} %` : "")));

  const ph = h("div", {}, h("p", { class: "muted" }, "PostHog lädt …"));
  el.replaceChildren(
    head("Übersicht", `Echte Nutzer ohne Bots · Stand ${dt(st.generated_at)}`, h("button", { onclick: route }, "Aktualisieren")),
    h("div", { class: "grid tiles" },
      tile("Nutzer", num(u.total), `+${num(u.new_7d)} in 7 Tagen · ${num(u.bots)} Bots`),
      tile("Neu heute", num(u.new_1d)),
      tile("Aktiv heute", num(u.active_1d), "etwas gepostet, zugesagt, geschrieben"),
      tile("Aktiv 7 Tage", num(u.active_7d), `${num(u.active_30d)} in 30 Tagen`),
      tile("Angemeldet 7 Tage", num(u.opened_7d), `${num(u.opened_1d)} heute`),
      tile("Offene Meldungen", num(m.open_reports), m.oldest_open ? `älteste ${ago(m.oldest_open)}` : "alles erledigt", oldestH > 12)),
    h("h2", { class: "section-title" }, "Inhalte"),
    h("div", { class: "grid tiles" },
      tile("Aktivitäten live", num(c.meetups_live), `${num(c.meetups_7d)} neu in 7 Tagen`),
      tile("Zusagen 7 Tage", num(c.joins_7d), `${num(c.totals.joins)} insgesamt`),
      tile("Momente live", num(c.moments_live), `${num(c.moments_7d)} in 7 Tagen`),
      tile("Nachrichten 7 Tage", num(c.messages_7d)),
      tile("Gruppen", num(c.groups)),
      tile("Listen", num(c.lists), `${num(c.dale_lists)} von dale`),
      tile("Events kommend", num(c.upcoming_events), `${num(c.events)} insgesamt`),
      tile("Feedback", num(m.feedback)),
      tile("Postfach neu", num(m.inbox_new), "Mails an @daleapp.de", m.inbox_new > 0)),
    h("h2", { class: "section-title" }, "Verlauf"),
    h("div", { class: "grid charts" },
      chart("signups", "neue Nutzer", "Neue Nutzer pro Tag"),
      chart("active", "aktive Nutzer", "Aktive Nutzer pro Tag"),
      chart("meetups", "Aktivitäten", "Gestartete Aktivitäten"),
      chart("joins", "Zusagen", "Zusagen"),
      chart("moments", "Momente", "Momente"),
      chart("messages", "Nachrichten", "Chat-Nachrichten")),
    h("h2", { class: "section-title" }, "Trichter", h("span", { class: "muted small" }, "letzte 30 Tage")),
    h("div", { class: "card funnel" },
      fStep("Konto angelegt", f.signed_up, f.signed_up),
      fStep("Etwas gemacht", f.did_something, f.signed_up),
      fStep("An 2+ Tagen aktiv", f.came_back, f.signed_up)),
    h("h2", { class: "section-title" }, "App-Nutzung (PostHog)"),
    ph);
  api("posthog").then((p) => {
    if (!p.configured) {
      ph.replaceChildren(h("div", { class: "empty" }, "Noch nicht verbunden. Sobald der PostHog-Schlüssel in Supabase hinterlegt ist (POSTHOG_PERSONAL_API_KEY), erscheinen hier tägliche Nutzer, Screens und Fehler."));
      return;
    }
    const dau = Array.isArray(p.dau) ? p.dau : [];
    const top = Array.isArray(p.top_events) ? p.top_events : [];
    const scr = Array.isArray(p.screens) ? p.screens : [];
    const err = Array.isArray(p.errors) ? p.errors : [];
    ph.replaceChildren(h("div", { class: "grid charts" },
      dau.length ? h("div", { class: "card chart" }, h("h3", {}, "Tägliche Nutzer (App geöffnet)"), h("div", { class: "big" }, num(dau.at(-1)?.[1] ?? 0)), h("div", { class: "muted small" }, "heute"),
        bars(dau.map((r) => String(r[0]).slice(0, 10)), dau.map((r) => r[1]), "Nutzer")) : null,
      err.length ? h("div", { class: "card chart" }, h("h3", {}, "Fehler und Abstürze"), h("div", { class: "big" }, num(sum(err.map((r) => r[1])))), h("div", { class: "muted small" }, "letzte 30 Tage"),
        bars(err.map((r) => String(r[0]).slice(0, 10)), err.map((r) => r[1]), "Fehler")) : null,
      h("div", { class: "card" }, h("h3", {}, "Häufigste Ereignisse (7 Tage)"),
        h("table", {}, h("tbody", {}, top.map((r) => h("tr", {}, h("td", {}, r[0]), h("td", { class: "nowrap" }, num(r[1]))))))),
      h("div", { class: "card" }, h("h3", {}, "Meistbesuchte Screens (7 Tage)"),
        h("table", {}, h("tbody", {}, scr.map((r) => h("tr", {}, h("td", {}, r[0] ?? "–"), h("td", { class: "nowrap" }, num(r[1])))))))));
  }).catch((e) => ph.replaceChildren(h("p", { class: "err" }, e.message)));
}

// ---------- Moderation ----------
const TYPE = { moment: "Moment", group_message: "Gruppen-Nachricht", meetup_message: "Aktivitäts-Chat", direct_message: "Direktnachricht",
  meetup: "Aktivität", event: "Event", group: "Gruppe", list: "Liste", question: "Frage", answer: "Antwort", profile: "Profil", mail: "Mail" };
function deadline(first) {
  const hLeft = 24 - (Date.now() - Date.parse(first)) / 3600000;
  if (hLeft <= 0) return h("span", { class: "badge bad" }, `24-h-Frist überschritten`);
  if (hLeft < 8) return h("span", { class: "badge warn" }, `noch ${Math.ceil(hLeft)} Std.`);
  return h("span", { class: "badge ok" }, `noch ${Math.floor(hLeft)} Std.`);
}
async function moderation(el) {
  const d = await api("moderation");
  openReports = d.items.reduce((n, i) => n + Number(i.reports), 0);
  const P = d.people;
  const actions = (type, id, authorId, hidden, adminHidden) => h("div", { class: "row" },
    adminHidden
      ? h("button", { onclick: async () => (await run(() => api("unhide", { type, id }), "Wieder sichtbar")) && route() }, "Wieder einblenden")
      : h("button", { onclick: async () => { const c = await confirmBox({ title: "Ausblenden?", text: "Niemand sieht den Inhalt mehr. Du kannst ihn später wieder einblenden.", ok: "Ausblenden", reason: true }); if (c && await run(() => api("hide", { type, id, reason: c.reason }), "Ausgeblendet")) route(); } }, "Ausblenden"),
    h("button", { class: "danger", onclick: async () => { const c = await confirmBox({ title: `${TYPE[type] ?? type} löschen?`, text: type === "profile" ? "Das löscht das ganze Konto mit allen Inhalten." : "Wird endgültig gelöscht, die Meldungen gelten als erledigt.", ok: "Löschen", danger: true, reason: true }); if (c && await run(() => api(type === "profile" ? "delete_user" : "delete", { type, id, reason: c.reason }), "Gelöscht")) route(); } }, "Löschen"),
    authorId && type !== "profile" ? h("button", { class: "danger", onclick: () => banFlow(authorId, P[authorId]) }, "Verfasser sperren") : null,
    type === "profile" ? h("button", { class: "danger", onclick: () => banFlow(id, P[id]) }, "Nutzer sperren") : null,
    h("span", { class: "spacer" }),
    h("button", { onclick: async () => { const c = await confirmBox({ title: "Als erledigt markieren?", text: "Kein Verstoß. Alle offenen Meldungen zu diesem Inhalt werden geschlossen.", ok: "Erledigt", reason: true }); if (c && await run(() => api("resolve", { type, id, note: c.reason }), "Erledigt")) route(); } }, "Kein Verstoß"));

  const card = (i) => {
    const p = i.preview || {};
    const media = p.media
      ? (p.media_type === "video" ? h("video", { class: "media", src: p.media, controls: true, muted: true }) : h("img", { class: "media", src: p.media, alt: "" }))
      : h("div", { class: "media" }, "kein Bild");
    return h("div", { class: "card" },
      h("div", { class: "row", style: { marginBottom: "12px" } },
        h("span", { class: "badge beere" }, TYPE[i.target_type] ?? i.target_type),
        h("b", {}, `${num(i.reporters)} Melder`), h("span", { class: "muted" }, `· ${num(i.reports)} Meldungen · zuerst ${ago(i.first_report)}`),
        deadline(i.first_report),
        i.admin_hidden ? h("span", { class: "badge" }, "von dir ausgeblendet") : i.hidden ? h("span", { class: "badge warn" }, "automatisch ausgeblendet (3+ Melder)") : null),
      h("div", { class: "mod" }, media,
        h("div", { class: "stack" },
          p.missing ? h("p", { class: "muted" }, "Inhalt gibt es nicht mehr (schon gelöscht).") : h("div", { class: "text" }, p.text || "(kein Text)"),
          h("div", { class: "row" }, h("span", { class: "muted small" }, "Von"), person(P[p.author_id]), p.created_at ? h("span", { class: "muted small" }, dt(p.created_at)) : null),
          h("div", {}, h("b", { class: "small" }, "Gründe"),
            h("ul", { class: "reasons" }, i.reports.map((r) => h("li", {}, r.reason || "(ohne Grund)", " ", h("span", { class: "muted small" }, `– ${P[r.reporter_id]?.username ? "@" + P[r.reporter_id].username : "jemand"}, ${ago(r.created_at)}`))))),
          actions(i.target_type, i.target_id, p.author_id, i.hidden, i.admin_hidden))));
  };
  el.replaceChildren(
    head("Moderation", "Apple verlangt, dass Meldungen innerhalb von 24 Stunden bearbeitet werden.", h("button", { onclick: route }, "Aktualisieren")),
    d.items.length ? h("div", { class: "stack" }, d.items.map(card)) : h("div", { class: "empty" }, "Keine offenen Meldungen. 🎉"),
    h("h2", { class: "section-title" }, "Von Admins ausgeblendet"),
    d.hidden.length ? h("table", {}, h("thead", {}, h("tr", {}, h("th", {}, "Art"), h("th", {}, "Grund"), h("th", {}, "Seit"), h("th", {}, ""))),
      h("tbody", {}, d.hidden.map((x) => h("tr", {}, h("td", {}, TYPE[x.target_type] ?? x.target_type), h("td", {}, x.reason || "–"), h("td", {}, dt(x.created_at)),
        h("td", {}, h("div", { class: "row" },
          h("button", { class: "sm", onclick: () => showContent(x.target_type, x.target_id) }, "Ansehen"),
          h("button", { class: "sm", onclick: async () => (await run(() => api("unhide", { type: x.target_type, id: x.target_id }), "Wieder sichtbar")) && route() }, "Einblenden"),
          h("button", { class: "sm danger", onclick: async () => { const c = await confirmBox({ title: "Endgültig löschen?", ok: "Löschen", danger: true }); if (c && await run(() => api("delete", { type: x.target_type, id: x.target_id }), "Gelöscht")) route(); } }, "Löschen")))))))
      : h("p", { class: "muted" }, "Nichts ausgeblendet."));
}
async function showContent(type, id) {
  const p = await run(() => api("preview", { type, id }));
  if (!p) return;
  drawer((box) => box.append(h("div", { class: "stack" }, h("h2", {}, TYPE[type] ?? type),
    p.media ? h("img", { src: p.media, style: { maxWidth: "100%", borderRadius: "12px" }, alt: "" }) : null,
    h("div", { class: "text card" }, p.text || "(kein Text)"),
    p.author_id ? h("a", { href: `#/nutzer/${p.author_id}` }, "Zum Verfasser") : null)));
}
async function banFlow(uid, p) {
  const name = p?.username ? "@" + p.username : "diesen Nutzer";
  let hours = 24;
  const seg = h("div", { class: "seg" });
  const opts = [[24, "24 Std."], [168, "7 Tage"], [720, "30 Tage"], [876000, "Dauerhaft"]];
  const draw = () => seg.replaceChildren(...opts.map(([v, l]) => h("button", { class: v === hours ? "on" : null, onclick: () => { hours = v; draw(); } }, l)));
  draw();
  const why = h("input", { placeholder: "Grund (nur fürs Protokoll)" });
  const wrap = h("div", { class: "modal-wrap" }, h("div", { class: "modal stack" },
    h("h2", {}, `${name} sperren`), h("p", { class: "muted" }, "Die Person kann sich nicht mehr anmelden. Ihre Inhalte bleiben, bis du sie löschst."),
    seg, why,
    h("div", { class: "row" }, h("span", { class: "spacer" }), h("button", { onclick: () => wrap.remove() }, "Abbrechen"),
      h("button", { class: "danger solid", onclick: async () => { wrap.remove(); if (await run(() => api("ban", { id: uid, hours, reason: why.value.trim() || null }), "Gesperrt")) route(); } }, "Sperren"))));
  document.body.append(wrap);
}

// ---------- Nutzer ----------
async function usersPage(el) {
  let filter = "real", q = "";
  const list = h("div", {}, "Lädt …");
  const load = async () => {
    const d = await api("users", { filter, q });
    list.replaceChildren(d.users.length ? h("table", {},
      h("thead", {}, h("tr", {}, h("th", {}, "Nutzer"), h("th", {}, "Anmeldung"), h("th", {}, "Dabei seit"), h("th", {}, "Zuletzt da"), h("th", {}, "Status"))),
      h("tbody", {}, d.users.map((u) => h("tr", { class: "click", onclick: () => (location.hash = `#/nutzer/${u.id}`) },
        h("td", {}, person(u)), h("td", {}, u.provider || "–"), h("td", {}, dt(u.created_at)), h("td", {}, ago(u.last_sign_in_at)),
        h("td", {}, banned(u.banned_until) ? h("span", { class: "badge bad" }, "gesperrt") : u.is_creator ? h("span", { class: "badge ok" }, "Creator") : ""))))) : h("div", { class: "empty" }, "Niemand gefunden."));
  };
  const seg = h("div", { class: "seg" });
  const drawSeg = () => seg.replaceChildren(...[["real", "Echte"], ["bots", "Bots"], ["all", "Alle"]].map(([k, l]) => h("button", { class: filter === k ? "on" : null, onclick: () => { filter = k; drawSeg(); load(); } }, l)));
  drawSeg();
  let t;
  const search = h("input", { class: "search", placeholder: "Name oder @nutzername", oninput: (e) => { clearTimeout(t); t = setTimeout(() => { q = e.target.value; load(); }, 300); } });
  el.replaceChildren(head("Nutzer", "Die letzten 200, neueste zuerst."), h("div", { class: "row", style: { marginBottom: "12px" } }, search, seg), list);
  await load();
}
const banned = (until) => until && Date.parse(until) > Date.now();

async function userPage(el, id) {
  const d = await api("user", { id });
  const p = d.profile, a = d.account || {};
  const isBanned = banned(a.banned_until);
  const f = {
    display_name: h("input", { value: p.display_name || "" }),
    username: h("input", { value: p.username || "" }),
    bio: h("textarea", { value: p.bio || "" }),
    avatar_url: h("input", { value: p.avatar_url || "" }),
    is_creator: h("input", { type: "checkbox", checked: p.is_creator }),
  };
  const save = async () => {
    const values = { display_name: f.display_name.value.trim(), username: f.username.value.trim(), bio: f.bio.value.trim(), avatar_url: f.avatar_url.value.trim(), is_creator: f.is_creator.checked };
    if (await run(() => api("save", { table: "profiles", id, values }), "Gespeichert")) route();
  };
  const delRow = (type, rid) => h("button", { class: "sm danger", onclick: async () => { const c = await confirmBox({ title: "Löschen?", ok: "Löschen", danger: true, reason: true }); if (c && await run(() => api("delete", { type, id: rid, reason: c.reason }), "Gelöscht")) route(); } }, "Löschen");
  el.replaceChildren(
    head(p.display_name || p.username, p.username ? "@" + p.username : "",
      p.is_demo ? h("span", { class: "badge bot" }, "Bot") : null,
      d.is_admin ? h("span", { class: "badge beere" }, "Admin") : null,
      isBanned ? h("span", { class: "badge bad" }, `gesperrt bis ${dt(a.banned_until)}`) : null),
    h("div", { class: "grid", style: { gridTemplateColumns: "minmax(0,1.2fr) minmax(0,1fr)" } },
      h("div", { class: "card stack" }, h("h2", {}, "Profil"),
        h("div", { class: "row" }, h("img", { class: "av", style: { width: "64px", height: "64px" }, src: p.avatar_url || null, alt: "" })),
        h("div", { class: "form" },
          h("label", { class: "f" }, h("span", {}, "Anzeigename"), f.display_name),
          h("label", { class: "f" }, h("span", {}, "Nutzername"), f.username),
          h("label", { class: "f full" }, h("span", {}, "Bio"), f.bio),
          h("label", { class: "f full" }, h("span", {}, "Profilbild-URL"), f.avatar_url),
          h("label", { class: "check full" }, f.is_creator, "Creator (Listen erscheinen als Creator-Listen)")),
        h("div", { class: "row" }, h("button", { class: "primary", onclick: save }, "Speichern"))),
      h("div", { class: "card stack" }, h("h2", {}, "Konto"),
        h("dl", { class: "kv" },
          h("dt", {}, "E-Mail"), h("dd", {}, a.email || "–"),
          h("dt", {}, "Anmeldung"), h("dd", {}, (a.providers || []).join(", ") || "–"),
          h("dt", {}, "Dabei seit"), h("dd", {}, dt(a.created_at || p.created_at)),
          h("dt", {}, "Zuletzt angemeldet"), h("dd", {}, dt(a.last_sign_in_at)),
          h("dt", {}, "Geburtsdatum"), h("dd", {}, d.private?.birthdate || "–"),
          h("dt", {}, "Zusagen"), h("dd", {}, num(d.joins)),
          h("dt", {}, "Meldungen gegen Profil"), h("dd", {}, num(d.reports_about.length)),
          h("dt", {}, "Hat gemeldet"), h("dd", {}, num(d.reports_by.length))),
        d.is_admin ? h("p", { class: "muted" }, "Admins können hier nicht gesperrt oder gelöscht werden.") : h("div", { class: "row" },
          isBanned ? h("button", { onclick: async () => (await run(() => api("unban", { id }), "Entsperrt")) && route() }, "Entsperren")
            : h("button", { class: "danger", onclick: () => banFlow(id, p) }, "Sperren"),
          h("button", { class: "danger", onclick: async () => {
            const c = await confirmBox({ title: "Konto endgültig löschen?", text: "Löscht das Konto mit allen Momenten, Nachrichten, Listen und Dateien. Das lässt sich nicht rückgängig machen.", ok: "Konto löschen", danger: true, typed: p.username || "löschen", reason: true });
            if (c && await run(() => api("delete_user", { id, reason: c.reason }), "Konto gelöscht")) location.hash = "#/nutzer";
          } }, "Konto löschen")))),
    h("h2", { class: "section-title" }, "Aktivitäten"),
    d.meetups.length ? h("table", {}, h("tbody", {}, d.meetups.map((m) => h("tr", {}, h("td", {}, m.activity || "–"), h("td", { class: "muted" }, m.note || ""), h("td", {}, dt(m.starts_at || m.created_at)), h("td", {}, delRow("meetup", m.id)))))) : h("p", { class: "muted" }, "Keine."),
    h("h2", { class: "section-title" }, "Momente"),
    d.moments.length ? h("table", {}, h("tbody", {}, d.moments.map((m) => h("tr", {}, h("td", {}, m.caption || "(ohne Text)"), h("td", {}, dt(m.created_at)), h("td", {}, h("div", { class: "row" }, h("button", { class: "sm", onclick: () => showContent("moment", m.id) }, "Ansehen"), delRow("moment", m.id))))))) : h("p", { class: "muted" }, "Keine."),
    h("h2", { class: "section-title" }, "Gruppen und Listen"),
    h("p", {}, d.groups.map((g) => g.groups?.name).filter(Boolean).join(", ") || "Keine Gruppen."),
    h("p", {}, d.lists.map((l) => l.title).join(", ") || "Keine Listen."),
    d.reports_about.length ? [h("h2", { class: "section-title" }, "Meldungen gegen dieses Profil"),
      h("table", {}, h("tbody", {}, d.reports_about.map((r) => h("tr", {}, h("td", {}, r.reason || "–"), h("td", {}, r.status), h("td", {}, dt(r.created_at))))))] : null);
}

// ---------- Inhalte ----------
const E = {
  groups: { title: "Gruppen", one: "Gruppe", sub: "Öffentliche Gruppen, die dale anlegt.", name: (r) => r.name, type: "group",
    cols: [["Gruppe", (r) => h("div", { class: "person" }, h("img", { class: "thumb", src: r.cover_url || null, alt: "" }), h("span", {}, h("b", {}, r.name), h("div", { class: "muted small" }, r.category || "")))],
      ["Mitglieder", (r) => num(r.members)], ["Sichtbar", (r) => (r.is_public ? "öffentlich" : "privat")], ["Angelegt", (r) => dt(r.created_at)]],
    fields: [["name", "Name", "text", true], ["category", "Kategorie", "text"], ["about", "Beschreibung", "textarea", true], ["cover_url", "Titelbild-URL", "text", true],
      ["city", "Stadt", "text"], ["is_public", "Öffentlich", "check"], ["women_only", "Nur für Frauen", "check"]] },
  lists: { title: "Listen", one: "Liste", sub: "dale-Listen und Listen der Nutzer.", name: (r) => r.title, type: "list",
    cols: [["Liste", (r) => h("div", { class: "person" }, h("img", { class: "thumb", src: r.cover_url || null, alt: "" }), h("span", {}, h("b", {}, `${r.emoji ? r.emoji + " " : ""}${r.title}`), h("div", { class: "muted small" }, (r.description || "").slice(0, 70))))],
      ["Spots", (r) => num(r.spots)], ["Sichtbar", (r) => (r.is_public ? "öffentlich" : "privat")], ["Läuft ab", (r) => (r.expires_at ? dt(r.expires_at) : "–")], ["Geändert", (r) => dt(r.updated_at)]],
    fields: [["title", "Titel", "text", true], ["emoji", "Emoji", "text"], ["description", "Beschreibung", "textarea", true], ["cover_url", "Titelbild-URL", "text", true],
      ["expires_at", "Läuft ab (optional, z. B. Saison)", "datetime"], ["is_public", "Öffentlich", "check"]] },
  events: { title: "Events", one: "Event", sub: "Eigene dale-Events und importierte Events.", name: (r) => r.title, type: "event",
    cols: [["Event", (r) => h("div", { class: "person" }, h("img", { class: "thumb", src: r.image_url || null, alt: "" }), h("span", {}, h("b", {}, r.title), h("div", { class: "muted small" }, r.category || "")))],
      ["Beginn", (r) => dt(r.starts_at)], ["Quelle", (r) => h("span", { class: "badge" }, r.source)], ["Preis", (r) => r.price_text || "–"]],
    fields: [["title", "Titel", "text", true], ["starts_at", "Beginn", "datetime"], ["ends_at", "Ende", "datetime"], ["description", "Beschreibung", "textarea", true],
      ["spot_id", "Ort", "spot", true], ["category", "Kategorie", "text"], ["price_text", "Preis (Text)", "text"], ["capacity", "Plätze (leer = unbegrenzt)", "number"],
      ["ticket_url", "Ticket-Link", "text", true], ["image_url", "Bild-URL", "text", true], ["is_public", "Öffentlich", "check"]] },
  meetups: { title: "Aktivitäten", one: "Aktivität", sub: "„Wer kommt mit?“ – von Nutzern und dale.", name: (r) => r.activity, type: "meetup",
    cols: [["Aktivität", (r) => h("span", {}, h("b", {}, r.activity || "–"), h("div", { class: "muted small" }, (r.note || "").slice(0, 70)))],
      ["Wann", (r) => dt(r.starts_at)], ["Zusagen", (r) => `${num(r.going)} / ${num(r.spots_needed)}`], ["Art", (r) => (r.kind === "gesuch" ? "Gesuch" : "Aktivität")],
      ["Status", (r) => (Date.parse(r.expires_at) > Date.now() ? h("span", { class: "badge ok" }, "live") : h("span", { class: "badge" }, "vorbei"))]],
    fields: [["activity", "Was (max. 40 Zeichen)", "text", true], ["note", "Notiz (max. 140)", "textarea", true], ["starts_at", "Wann (bis 14 Tage)", "datetime"],
      ["spots_needed", "Gesuchte Leute (1–20)", "number"], ["spot_id", "Ort", "spot", true], ["image_url", "Bild-URL", "text", true],
      ["join_mode", "Beitreten", "select", false, [["open", "Jeder kann zusagen"], ["pick", "Ich wähle aus"]]],
      ["kind", "Art", "select", false, [["activity", "Aktivität"], ["gesuch", "Gesuch"]]]] },
};

async function entityPage(table, el0) {
  const el = el0 || document.querySelector(".main > div");
  const cfg = E[table];
  let q = "", owner = table === "events" ? "all" : "dale", extra = table === "events" ? { upcoming: true } : table === "meetups" ? { live: true } : {};
  const list = h("div", {}, "Lädt …");
  const load = async () => {
    const d = await api("list", { table, q, owner: owner === "dale" ? "dale" : null, ...extra });
    const P = d.people;
    list.replaceChildren(d.rows.length ? h("table", {},
      h("thead", {}, h("tr", {}, cfg.cols.map(([l]) => h("th", {}, l)), h("th", {}, "Von"))),
      h("tbody", {}, d.rows.map((r) => h("tr", { class: "click", onclick: () => editEntity(table, r.id, load) },
        cfg.cols.map(([, f]) => h("td", {}, f(r))), h("td", {}, person(P[r.owner_id ?? r.host_id])))))) : h("div", { class: "empty" }, "Nichts gefunden."));
  };
  const seg = h("div", { class: "seg" });
  const drawSeg = () => seg.replaceChildren(...[["dale", "Von dale"], ["all", "Alle"]].map(([k, l]) => h("button", { class: owner === k ? "on" : null, onclick: () => { owner = k; drawSeg(); load(); } }, l)));
  drawSeg();
  const toggle = table === "events" || table === "meetups"
    ? h("label", { class: "check" }, h("input", { type: "checkbox", checked: true, onchange: (e) => { extra = e.target.checked ? (table === "events" ? { upcoming: true } : { live: true }) : {}; load(); } }), table === "events" ? "nur kommende" : "nur live")
    : null;
  let t;
  const search = h("input", { class: "search", placeholder: "Suchen …", oninput: (e) => { clearTimeout(t); t = setTimeout(() => { q = e.target.value; load(); }, 300); } });
  el.replaceChildren(head(cfg.title, cfg.sub, h("button", { class: "primary", onclick: () => editEntity(table, null, load) }, `Neue ${cfg.one}`.replace("Neue Event", "Neues Event"))),
    h("div", { class: "row", style: { marginBottom: "12px" } }, search, seg, toggle), list);
  await load();
}

function spotPicker(onPick) {
  const res = h("ul", { class: "spots" });
  const inp = h("input", { placeholder: "Ort suchen, z. B. „Café Frischhut“" });
  let t;
  inp.addEventListener("input", () => {
    clearTimeout(t);
    t = setTimeout(async () => {
      if (inp.value.trim().length < 2) return res.replaceChildren();
      res.replaceChildren(h("li", { class: "muted" }, "Sucht …"));
      try {
        const r = await fn("places-search", { q: inp.value.trim(), lat: 48.137, lng: 11.575, radiusKm: 30 });
        res.replaceChildren(...(r.results || []).map((p) => h("li", {},
          h("span", {}, h("b", {}, p.name), h("div", { class: "muted small" }, [p.typeLabel, p.shortAddress].filter(Boolean).join(" · "))),
          h("span", { class: "spacer" }), h("button", { class: "sm", onclick: () => { placeCache.set(p.placeId, { id: p.placeId, name: p.name, shortAddress: p.shortAddress }); onPick(p); } }, "Wählen"))));
        if (!r.results?.length) res.replaceChildren(h("li", { class: "muted" }, "Nichts gefunden."));
      } catch (e) { res.replaceChildren(h("li", { class: "err" }, e.message)); }
    }, 400);
  });
  return h("div", { class: "stack" }, inp, res);
}

async function editEntity(table, id, reload) {
  const cfg = E[table];
  const d = id ? await run(() => api("get", { table, id })) : { row: { is_public: true, spots_needed: 3, join_mode: "open", kind: "activity", city: "München" } };
  if (!d) return;
  const r = d.row;
  // Spot-Name für vorhandenen Ort
  let spotLabel = h("span", { class: "muted" }, r.spot_id ? "Ort gewählt" : "kein Ort");
  let spotId = r.spot_id ?? null;
  if (r.spot_id) {
    const s = await api("spots", { ids: [r.spot_id] }).catch(() => null);
    const g = s?.rows?.[0]?.google_place_id;
    if (g) { const c = await placeNames([g]); spotLabel = h("span", {}, c.get(g)?.name || "Ort", " ", h("span", { class: "muted small" }, c.get(g)?.shortAddress || "")); }
  }
  drawer((box, close) => {
    const inputs = {};
    const fieldEls = cfg.fields.map(([key, label, kind, full, options]) => {
      let input;
      if (kind === "textarea") input = h("textarea", { value: r[key] ?? "" });
      else if (kind === "check") input = h("input", { type: "checkbox", checked: !!r[key] });
      else if (kind === "datetime") input = h("input", { type: "datetime-local", value: toLocalInput(r[key]) });
      else if (kind === "number") input = h("input", { type: "number", value: r[key] ?? "" });
      else if (kind === "select") input = h("select", {}, options.map(([v, l]) => h("option", { value: v, selected: r[key] === v ? true : null }, l)));
      else if (kind === "spot") {
        const holder = h("div", { class: "row" }, spotLabel);
        const pickBox = h("div");
        input = { get value() { return spotId; } };
        const wrap = h("div", { class: "stack" }, h("div", { class: "row" }, holder, h("span", { class: "spacer" }),
          h("button", { class: "sm", type: "button", onclick: () => pickBox.replaceChildren(spotPicker((p) => { spotId = p.spotId; holder.replaceChildren(h("span", {}, p.name, " ", h("span", { class: "muted small" }, p.shortAddress || ""))); pickBox.replaceChildren(); })) }, "Ort wählen"),
          spotId ? h("button", { class: "sm ghost", type: "button", onclick: () => { spotId = null; holder.replaceChildren(h("span", { class: "muted" }, "kein Ort")); } }, "entfernen") : null), pickBox);
        inputs[key] = input;
        return h("div", { class: "f full" }, h("label", { class: "f" }, h("span", {}, label)), wrap);
      } else input = h("input", { value: r[key] ?? "" });
      inputs[key] = input;
      if (kind === "check") return h("label", { class: "check" + (full ? " full" : "") }, input, label);
      return h("label", { class: "f" + (full ? " full" : "") }, h("span", {}, label), input);
    });
    const collect = () => {
      const v = {};
      for (const [key, , kind] of cfg.fields) {
        const i = inputs[key];
        if (kind === "check") v[key] = i.checked;
        else if (kind === "datetime") v[key] = fromLocalInput(i.value);
        else if (kind === "number") v[key] = i.value === "" ? null : Number(i.value);
        else if (kind === "spot") v[key] = spotId;
        else v[key] = typeof i.value === "string" ? i.value.trim() : i.value;
      }
      return v;
    };
    const save = async () => {
      const res = await run(() => api("save", { table, id, values: collect() }), "Gespeichert");
      if (!res) return;
      close();
      reload?.();
      if (!id && table === "lists") editEntity("lists", res.row.id, reload);
    };
    const del = id ? h("button", { class: "danger", onclick: async () => {
      const c = await confirmBox({ title: `${cfg.one} löschen?`, text: "Endgültig, mit allem was dranhängt.", ok: "Löschen", danger: true, reason: true });
      if (c && await run(() => api("delete", { type: cfg.type, id, reason: c.reason }), "Gelöscht")) { close(); reload?.(); }
    } }, "Löschen") : null;
    const hide = id ? h("button", { onclick: async () => { const c = await confirmBox({ title: "Ausblenden?", text: "Niemand sieht es mehr, bis du es wieder einblendest (Seite Moderation).", ok: "Ausblenden", reason: true }); if (c) await run(() => api("hide", { type: cfg.type, id, reason: c.reason }), "Ausgeblendet"); } }, "Ausblenden") : null;

    box.append(h("div", { class: "stack" },
      h("div", { class: "row" }, h("h2", {}, id ? cfg.name(r) || cfg.one : `Neue ${cfg.one}`.replace("Neue Event", "Neues Event")), h("span", { class: "spacer" }), h("button", { class: "ghost", onclick: close }, "Schließen")),
      !id ? h("p", { class: "muted" }, "Wird als dale angelegt.") : h("p", { class: "muted small" }, `Angelegt ${dt(r.created_at)}`),
      h("div", { class: "form" }, fieldEls),
      h("div", { class: "row" }, h("button", { class: "primary", onclick: save }, "Speichern"), h("span", { class: "spacer" }), table === "meetups" || table === "groups" ? hide : null, del),
      table === "lists" && id ? listSpotsBlock(id, d.spots) : null,
      table === "groups" && id ? groupMembersBlock(id, d.members, d.people) : null,
      table === "meetups" && id ? h("div", { class: "stack" }, h("h3", {}, `Zusagen (${d.joins.length})`),
        d.joins.length ? h("ul", { class: "spots" }, d.joins.map((j) => h("li", {}, person(d.people[j.user_id]), h("span", { class: "spacer" }), h("span", { class: "badge" }, j.status)))) : h("p", { class: "muted" }, "Noch niemand.")) : null));
  });
}

function listSpotsBlock(listId, spots) {
  const ul = h("ul", { class: "spots" });
  let order = spots.map((s) => s.spot_id);
  const byId = Object.fromEntries(spots.map((s) => [s.spot_id, s]));
  const draw = async () => {
    const cache = await placeNames(spots.map((s) => s.spots?.google_place_id));
    ul.replaceChildren(...order.map((sid, i) => {
      const s = byId[sid];
      const p = cache.get(s.spots?.google_place_id) || {};
      const note = h("input", { value: s.note || "", placeholder: "Notiz (warum hin?)", style: { maxWidth: "220px" },
        onchange: (e) => run(() => api("list_spots", { op: "note", list_id: listId, spot_id: sid, note: e.target.value.trim() }), "Notiz gespeichert") });
      const move = async (dir) => {
        const j = i + dir;
        if (j < 0 || j >= order.length) return;
        [order[i], order[j]] = [order[j], order[i]];
        draw();
        await run(() => api("list_spots", { op: "order", list_id: listId, spot_ids: order }));
      };
      return h("li", {}, h("b", { class: "muted small", style: { width: "20px" } }, i + 1),
        h("span", { style: { flex: 1, minWidth: 0 } }, h("b", {}, p.name || "Ort"), h("div", { class: "muted small" }, [p.typeLabel, p.shortAddress].filter(Boolean).join(" · ") || s.spots?.category || "")),
        note,
        h("button", { class: "sm ghost", title: "nach oben", onclick: () => move(-1) }, "↑"),
        h("button", { class: "sm ghost", title: "nach unten", onclick: () => move(1) }, "↓"),
        h("button", { class: "sm danger", onclick: async () => {
          if (await run(() => api("list_spots", { op: "remove", list_id: listId, spot_id: sid }), "Entfernt")) { order = order.filter((x) => x !== sid); draw(); }
        } }, "Entfernen"));
    }));
    if (!order.length) ul.replaceChildren(h("li", { class: "muted" }, "Noch keine Spots."));
  };
  draw();
  const picker = spotPicker(async (p) => {
    if (order.includes(p.spotId)) return toast("Ist schon in der Liste", true);
    if (await run(() => api("list_spots", { op: "add", list_id: listId, spot_id: p.spotId }), "Hinzugefügt")) {
      byId[p.spotId] = { spot_id: p.spotId, note: null, spots: { google_place_id: p.placeId, category: p.category } };
      spots.push(byId[p.spotId]);
      order.push(p.spotId);
      draw();
    }
  });
  return h("div", { class: "stack" }, h("h3", {}, "Spots in der Liste"), ul, h("h3", {}, "Spot hinzufügen"), picker);
}

function groupMembersBlock(groupId, members, people) {
  return h("div", { class: "stack" }, h("h3", {}, `Mitglieder (${members.length})`),
    h("ul", { class: "spots" }, members.map((m) => h("li", {}, person(people[m.user_id], `${m.role === "host" ? "Gastgeber" : "Mitglied"} · seit ${dt(m.joined_at)}`), h("span", { class: "spacer" }),
      h("button", { class: "sm", onclick: async (e) => { const role = m.role === "host" ? "member" : "host"; if (await run(() => api("group_member", { op: "role", group_id: groupId, user_id: m.user_id, role }), "Rolle geändert")) { m.role = role; e.target.textContent = role === "host" ? "zu Mitglied" : "zu Gastgeber"; } } }, m.role === "host" ? "zu Mitglied" : "zu Gastgeber"),
      h("button", { class: "sm danger", onclick: async (e) => { const c = await confirmBox({ title: "Aus der Gruppe entfernen?", ok: "Entfernen", danger: true }); if (c && await run(() => api("group_member", { op: "remove", group_id: groupId, user_id: m.user_id }), "Entfernt")) e.target.closest("li").remove(); } }, "Entfernen")))));
}

// ---------- Postfach (Mails an @daleapp.de) ----------
const MAIL_ST = { neu: "Neu", erledigt: "Erledigt", spam: "Spam" };
let inboxTab = "neu";
function mailText(m) {
  if (m.body_text?.trim()) return m.body_text;
  if (!m.body_html) return "";
  // HTML nur als Text anzeigen: DOMParser führt keine Skripte aus und lädt keine Bilder.
  const doc = new DOMParser().parseFromString(m.body_html, "text/html");
  doc.querySelectorAll("style,script,head").forEach((n) => n.remove());
  doc.querySelectorAll("br").forEach((n) => n.replaceWith("\n"));
  doc.querySelectorAll("p,div,li,tr,h1,h2,h3").forEach((n) => n.append("\n"));
  return (doc.body?.textContent ?? "").replace(/\n{3,}/g, "\n\n").trim();
}
async function inboxPage(el) {
  const d = await api("inbox", { status: inboxTab });
  inboxNew = d.counts.neu;
  document.querySelector('.nav a[href="#/postfach"] .badge')?.replaceChildren(String(inboxNew || ""));
  const replies = {};
  for (const r of d.replies) (replies[r.target_id] ??= []).push(r);
  const setStatus = async (m, status, msg) => { if (await run(() => api("inbox_status", { id: m.id, status }), msg)) route(); };
  const card = (m) => {
    const box = h("textarea", { placeholder: `Antwort an ${m.from_addr} …`, rows: 5 });
    const replyArea = h("div", { class: "stack", hidden: true }, box,
      h("div", { class: "row" },
        h("span", { class: "muted small" }, "Geht von hallo@daleapp.de raus. Die Mail wird danach als erledigt markiert."),
        h("span", { class: "spacer" }),
        h("button", { onclick: () => { replyArea.hidden = true; } }, "Abbrechen"),
        h("button", { class: "primary", onclick: async (e) => {
          if (!box.value.trim()) return toast("Antwort ist leer", true);
          e.target.disabled = true;
          if (await run(() => api("inbox_reply", { id: m.id, text: box.value }), "Antwort gesendet")) route();
          else e.target.disabled = false;
        } }, "Senden")));
    const att = Array.isArray(m.attachments) ? m.attachments : [];
    return h("div", { class: "card stack mail" },
      h("div", { class: "row" },
        h("b", {}, m.subject || "(ohne Betreff)"), h("span", { class: "spacer" }),
        h("span", { class: "muted small", title: dt(m.received_at) }, ago(m.received_at))),
      h("div", { class: "muted small" }, `Von ${m.from_addr} · an ${(m.to_addrs || []).join(", ")}${m.cc_addrs?.length ? ` · cc ${m.cc_addrs.join(", ")}` : ""}`),
      h("div", { class: "text" }, mailText(m) || "(kein Text)"),
      att.length ? h("div", { class: "muted small" }, `Anhänge: ${att.map((a) => a.filename || a.name || "Datei").join(", ")} (nur in Resend abrufbar)`) : null,
      ...(replies[m.id] ?? []).map((r) => h("div", { class: "reply" },
        h("div", { class: "muted small" }, `Antwort von ${d.people[r.admin_id]?.display_name || "Admin"} · ${dt(r.created_at)}`),
        h("div", { style: { whiteSpace: "pre-wrap", marginTop: "6px" } }, r.detail?.text ?? ""))),
      m.status !== "neu" && m.handled_at ? h("div", { class: "muted small" }, `${MAIL_ST[m.status]} von ${d.people[m.handled_by]?.display_name || "Admin"} · ${dt(m.handled_at)}`) : null,
      replyArea,
      h("div", { class: "row" },
        h("button", { class: "primary", onclick: () => { replyArea.hidden = false; box.focus(); } }, "Antworten"),
        m.status === "neu"
          ? h("button", { onclick: () => setStatus(m, "erledigt", "Erledigt") }, "Erledigt")
          : h("button", { onclick: () => setStatus(m, "neu", "Wieder offen") }, "Wieder öffnen"),
        m.status !== "spam" ? h("button", { onclick: () => setStatus(m, "spam", "Als Spam markiert") }, "Spam") : null));
  };
  el.replaceChildren(
    head("Postfach", "Mails an hallo@ und alle anderen Adressen @daleapp.de.",
      h("div", { class: "seg" }, Object.entries(MAIL_ST).map(([k, label]) =>
        h("button", { class: k === inboxTab ? "on" : null, onclick: () => { inboxTab = k; route(); } }, `${label} (${num(d.counts[k])})`))),
      h("button", { onclick: route }, "Aktualisieren")),
    d.rows.length ? h("div", { class: "stack" }, d.rows.map(card))
      : h("div", { class: "empty" }, inboxTab === "neu" ? "Keine neuen Mails." : "Nichts hier."));
}

// ---------- Warteliste (Belal 15.12.: Start nur in München) ----------
async function waitlistPage(el) {
  const d = await api("waitlist");
  const total = d.cities.reduce((x, c) => x + c.total, 0);
  const max = Math.max(1, ...d.cities.map((c) => c.total));
  const live = d.regions.filter((r) => r.live).map((r) => `${r.name} (${r.radius_km} km)`).join(", ") || "München (25 km, Standard)";
  el.replaceChildren(
    head("Warteliste", `Leute außerhalb des dale-Gebiets, die Bescheid wollen. Live: ${live}.`, h("button", { onclick: route }, "Aktualisieren")),
    h("div", { class: "grid tiles" },
      tile("Einträge", num(total), `${num(d.cities.length)} Städte`),
      tile("Neu 7 Tage", num(d.cities.reduce((x, c) => x + c.last7, 0))),
      tile("Mit Mitteilung", num(d.cities.reduce((x, c) => x + c.push, 0)), "aus der App"),
      tile("Mit E-Mail", num(d.cities.reduce((x, c) => x + c.email, 0)), "App und Website")),
    h("h2", { class: "section-title" }, "Nach Stadt"),
    d.cities.length ? h("div", { class: "card stack" }, d.cities.map((c) => h("div", { class: "step" },
      h("span", {}, c.city),
      h("div", { class: "barbg" }, h("div", { class: "barfill", style: { width: `${Math.max(1, (c.total / max) * 100)}%` } })),
      h("b", {}, `${num(c.total)} `, h("span", { class: "muted small" }, `${num(c.push)} Push · ${num(c.email)} Mail · zuletzt ${ago(c.last_at)}`)))))
      : h("div", { class: "empty" }, "Noch niemand auf der Warteliste."),
    h("h2", { class: "section-title" }, "Neueste Einträge"),
    d.rows.length ? h("table", {}, h("thead", {}, h("tr", {}, h("th", {}, "Wann"), h("th", {}, "Stadt"), h("th", {}, "Wer"), h("th", {}, "E-Mail"), h("th", {}, "Push"), h("th", {}, "Quelle"))),
      h("tbody", {}, d.rows.map((r) => h("tr", {}, h("td", { class: "nowrap" }, dt(r.created_at)), h("td", {}, r.city),
        h("td", {}, r.user_id ? person(d.people[r.user_id]) : "–"), h("td", {}, r.email || "–"),
        h("td", {}, r.push ? "ja" : "–"), h("td", {}, r.source === "web" ? "Website" : "App")))))
      : null);
}

// ---------- Redaktion (dale-Team) ----------
const TEAMTYPE = { meetup: "Aktivität", group_message: "Gruppen-Nachricht", list: "Liste" };
async function teamPage(el) {
  const d = await api("team");
  const P = d.people;
  const feed = h("div", {}, h("p", { class: "muted" }, "Lädt …"));
  let feedFor = null;
  const loadFeed = async () => {
    const f = await api("team_feed", feedFor ? { user_id: feedFor } : {});
    feed.replaceChildren(f.items.length ? h("table", {},
      h("thead", {}, h("tr", {}, h("th", {}, "Wann"), h("th", {}, "Wer"), h("th", {}, "Was"), h("th", {}, "Inhalt"), h("th", {}, ""))),
      h("tbody", {}, f.items.map((x) => h("tr", {},
        h("td", { class: "nowrap" }, dt(x.at)), h("td", {}, person(f.people[x.who])),
        h("td", {}, h("span", { class: "badge" }, TEAMTYPE[x.type] ?? x.type)),
        h("td", {}, h("div", {}, x.text), h("div", { class: "muted small" },
          x.type === "meetup" ? `${x.sub.split(" · ")[0]} · ${dt(x.starts_at)} · ${num(x.joins)} Zusagen` : x.sub)),
        h("td", {}, h("button", { class: "sm danger", onclick: async () => {
          const c = await confirmBox({ title: "Löschen?", ok: "Löschen", danger: true });
          if (c && await run(() => api("delete", { type: x.type, id: x.id }), "Gelöscht")) loadFeed();
        } }, "Löschen")))))) : h("div", { class: "empty" }, "Noch nichts gepostet."));
  };
  const save = async (body, msg) => (await run(() => api("team_save", body), msg)) && route();
  const rows = d.members.map((m) => {
    const p = P[m.user_id];
    return h("tr", {},
      h("td", {}, person(p)),
      h("td", {}, h("b", {}, m.focus), h("div", { class: "muted small" }, m.group ?? "")),
      h("td", {}, h("label", { class: "check" }, h("input", { type: "checkbox", checked: m.active, onchange: (e) => save({ user_id: m.user_id, active: e.target.checked }, e.target.checked ? "Aktiv" : "Pausiert") }), m.active ? "aktiv" : "aus")),
      h("td", {}, h("select", { onchange: (e) => save({ user_id: m.user_id, per_week: Number(e.target.value) }, "Takt gespeichert") },
        [0, 1, 2, 3, 4, 5, 7].map((n) => h("option", { value: n, selected: n === m.per_week ? "" : null }, n === 0 ? "nur manuell" : `${n} pro Woche`)))),
      h("td", { class: "nowrap" }, `${num(m.upcoming)} kommend`, h("div", { class: "muted small" }, `${num(m.made30)} Aktivitäten · ${num(m.msgs30)} Nachrichten (30 T.)`)),
      h("td", { class: "nowrap muted" }, ago(m.last_post_at)),
      h("td", { class: "nowrap" },
        h("button", { class: "sm", onclick: async () => { if (await run(() => api("team_post", { user_id: m.user_id, kind: "auto" }), "Aktivität angelegt")) { route(); } } }, "Jetzt Aktivität"),
        " ", h("button", { class: "sm", onclick: () => postAs(d, m, route) }, "Als … posten"),
        " ", h("button", { class: "sm ghost", onclick: () => { feedFor = feedFor === m.user_id ? null : m.user_id; loadFeed(); } }, "Verlauf")));
  });
  el.replaceChildren(
    head("Redaktion", "Die dale-Team-Profile. Sichtbar als „… von dale“ mit Bio „dale-Redaktion“. Keine Check-ins, keine Schein-Zusagen, Privatnachrichten bekommen einen festen Satz.",
      h("button", { class: d.paused ? "primary" : "danger", onclick: () => save({ paused: !d.paused }, d.paused ? "Team läuft wieder" : "Team pausiert") }, d.paused ? "Team fortsetzen" : "Ganzes Team pausieren"),
      h("button", { onclick: route }, "Aktualisieren")),
    d.paused ? h("p", { class: "err" }, "Pausiert: Es entstehen keine automatischen Aktivitäten. Posten von Hand geht weiter.") : null,
    d.members.length ? h("table", {}, h("thead", {}, h("tr", {}, ["Person", "Richtung", "Status", "Takt", "Inhalte", "Zuletzt", ""].map((t) => h("th", {}, t)))), h("tbody", {}, rows))
      : h("div", { class: "empty" }, "Noch keine Team-Profile eingerichtet."),
    h("h2", { class: "section-title" }, "Was das Team gepostet hat"),
    h("p", { class: "muted small" }, "Neueste zuerst. „Verlauf“ bei einer Person filtert, nochmal tippen zeigt wieder alle."),
    feed);
  await loadFeed();
}

function postAs(d, m, done) {
  drawer((box, close) => {
    let kind = "activity", spot = null;
    const body = h("div", { class: "stack" });
    const seg = h("div", { class: "seg" });
    const draw = () => {
      seg.replaceChildren(...[["activity", "Aktivität"], ["message", "Gruppen-Nachricht"]].map(([k, l]) => h("button", { class: kind === k ? "on" : null, onclick: () => { kind = k; draw(); } }, l)));
      if (kind === "activity") {
        const note = h("textarea", { rows: 3, placeholder: "Text (leer = passender Vorschlag)" });
        const when = h("input", { type: "datetime-local" });
        const res = h("ul", { class: "spots" });
        const chosen = h("p", { class: "muted small" }, spot ? `Ort: ${spot.name}` : "Ort: automatisch passend zur Richtung");
        let t;
        const q = h("input", { placeholder: "Ort aus der dale-Datenbank suchen (kostet nichts)", oninput: () => {
          clearTimeout(t);
          t = setTimeout(async () => {
            const r = await run(() => api("team_spots", { q: q.value }));
            res.replaceChildren(...(r?.rows ?? []).map((s) => h("li", {}, h("span", {}, h("b", {}, s.name), h("div", { class: "muted small" }, [s.kind_label, s.district].filter(Boolean).join(" · "))),
              h("span", { class: "spacer" }), h("button", { class: "sm", onclick: () => { spot = s; chosen.textContent = `Ort: ${s.name}`; res.replaceChildren(); } }, "Wählen"))));
          }, 300);
        } });
        const announce = h("input", { type: "checkbox", checked: true });
        body.replaceChildren(
          h("label", { class: "f" }, h("span", {}, "Ort"), q, res, chosen),
          h("label", { class: "f" }, h("span", {}, "Wann (leer = nächster passender Termin)"), when),
          h("label", { class: "f" }, h("span", {}, "Text"), note),
          h("label", { class: "check" }, announce, `In der Gruppe „${m.group ?? "–"}“ ankündigen`),
          h("button", { class: "primary", onclick: async () => {
            const r = await run(() => api("team_post", { user_id: m.user_id, kind: "activity", spot_id: spot?.id, starts_at: fromLocalInput(when.value), note: note.value.trim() || null, announce: announce.checked }), "Aktivität angelegt");
            if (r) { close(); done(); }
          } }, "Aktivität anlegen"));
      } else {
        const g = h("select", {}, d.groups.map((x) => h("option", { value: x.id, selected: x.name === m.group ? "" : null }, x.name)));
        const text = h("textarea", { rows: 4, placeholder: "Nachricht" });
        body.replaceChildren(
          h("label", { class: "f" }, h("span", {}, "Gruppe"), g),
          h("label", { class: "f" }, h("span", {}, "Nachricht"), text),
          h("button", { class: "primary", onclick: async () => {
            const r = await run(() => api("team_post", { user_id: m.user_id, kind: "message", group_id: g.value, body: text.value }), "Gepostet");
            if (r) { close(); done(); }
          } }, "Posten"));
      }
    };
    draw();
    box.append(h("div", { class: "stack" }, h("h2", {}, `Als ${d.people[m.user_id]?.display_name ?? m.key} posten`),
      h("p", { class: "muted small" }, `Richtung: ${m.focus}. Listen legst du unter „Listen“ an und wählst dort die Person als Besitzer.`), seg, body,
      h("button", { class: "ghost", onclick: close }, "Schließen")));
  });
}

// ---------- Feedback und Protokoll ----------
const TOPIC = { bug: ["Fehler", "bad"], idea: ["Idee", "ok"], content: ["Inhalt", "warn"], other: ["Sonstiges", ""] };
async function feedbackPage(el) {
  const d = await api("feedback");
  el.replaceChildren(head("Feedback", "Was Nutzer über „Feedback geben“ in der App schicken."),
    d.rows.length ? h("div", { class: "stack" }, d.rows.map((f) => h("div", { class: "card stack" },
      h("div", { class: "row" }, h("span", { class: `badge ${TOPIC[f.topic]?.[1] ?? ""}` }, TOPIC[f.topic]?.[0] ?? f.topic), person(d.people[f.user_id]), h("span", { class: "spacer" }),
        h("span", { class: "muted small" }, [f.app_version, f.device, dt(f.created_at)].filter(Boolean).join(" · "))),
      h("div", { class: "text", style: { whiteSpace: "pre-wrap" } }, f.body)))) : h("div", { class: "empty" }, "Noch kein Feedback."));
}
const ACT = { hide: "ausgeblendet", unhide: "eingeblendet", resolve: "Meldung erledigt", delete: "gelöscht", ban: "gesperrt", unban: "entsperrt",
  delete_user: "Konto gelöscht", create: "angelegt", update: "bearbeitet", list_spots_add: "Spot hinzugefügt", list_spots_remove: "Spot entfernt",
  list_spots_order: "Reihenfolge geändert", list_spots_note: "Notiz geändert", group_member_remove: "Mitglied entfernt", group_member_role: "Rolle geändert",
  mail_reply: "Mail beantwortet", team_update: "Team-Person geändert", team_pause: "Team pausiert", team_resume: "Team läuft wieder",
  team_activity: "Team-Aktivität angelegt", team_message: "Team-Nachricht gepostet", mail_erledigt: "Mail erledigt", mail_neu: "Mail wieder offen", mail_spam: "Mail als Spam" };
async function logPage(el) {
  const d = await api("log");
  el.replaceChildren(head("Protokoll", "Alles, was im Dashboard geändert wurde."),
    d.rows.length ? h("table", {}, h("thead", {}, h("tr", {}, h("th", {}, "Wann"), h("th", {}, "Wer"), h("th", {}, "Was"), h("th", {}, "Bei"), h("th", {}, "Grund"))),
      h("tbody", {}, d.rows.map((l) => h("tr", {}, h("td", { class: "nowrap" }, dt(l.created_at)), h("td", {}, d.people[l.admin_id]?.display_name || "–"),
        h("td", {}, ACT[l.action] ?? l.action), h("td", {}, `${TYPE[l.target_type] ?? E[l.target_type]?.one ?? l.target_type ?? ""}`),
        h("td", { class: "muted" }, l.detail?.reason || l.detail?.note || "")))))
      : h("div", { class: "empty" }, "Noch nichts passiert."));
}

start();
