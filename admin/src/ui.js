// Kleine DOM-Helfer. Texte werden immer als Text gesetzt (nie als HTML), damit Nutzerinhalte kein Script einschleusen.
export function h(tag, attrs, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === null || v === undefined || v === false) continue;
    if (k === "class") el.className = v;
    else if (k === "style" && typeof v === "object") Object.assign(el.style, v);
    else if (k.startsWith("on") && typeof v === "function") el.addEventListener(k.slice(2), v);
    else if (k === "value") el.value = v;
    else if (k === "checked") el.checked = !!v;
    else el.setAttribute(k, v === true ? "" : String(v));
  }
  add(el, kids);
  return el;
}
function add(el, kids) {
  for (const k of kids.flat(Infinity)) {
    if (k === null || k === undefined || k === false) continue;
    el.append(k instanceof Node ? k : document.createTextNode(String(k)));
  }
}
export const svgNS = "http://www.w3.org/2000/svg";
export function s(tag, attrs, ...kids) {
  const el = document.createElementNS(svgNS, tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (k.startsWith("on") && typeof v === "function") el.addEventListener(k.slice(2), v);
    else if (v !== null && v !== undefined) el.setAttribute(k, String(v));
  }
  for (const k of kids.flat()) if (k != null) el.append(k instanceof Node ? k : document.createTextNode(String(k)));
  return el;
}

let toastTimer;
export function toast(msg, err = false) {
  const t = document.getElementById("toast");
  t.textContent = msg;
  t.className = "on" + (err ? " err" : "");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (t.className = ""), err ? 5000 : 2600);
}

const fmtNum = new Intl.NumberFormat("de-DE");
export const num = (n) => (n === null || n === undefined ? "–" : fmtNum.format(n));
const fmtDate = new Intl.DateTimeFormat("de-DE", { day: "2-digit", month: "2-digit", year: "2-digit", hour: "2-digit", minute: "2-digit", timeZone: "Europe/Berlin" });
export const dt = (iso) => (iso ? fmtDate.format(new Date(iso)) : "–");
export function ago(iso) {
  if (!iso) return "–";
  const m = Math.round((Date.now() - Date.parse(iso)) / 60000);
  if (m < 1) return "gerade";
  if (m < 60) return `vor ${m} Min.`;
  const hh = Math.round(m / 60);
  if (hh < 48) return `vor ${hh} Std.`;
  return `vor ${Math.round(hh / 24)} Tagen`;
}
// Für <input type="datetime-local"> in deutscher Zeit
export function toLocalInput(iso) {
  if (!iso) return "";
  const d = new Date(iso);
  const p = (n) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`;
}
export const fromLocalInput = (v) => (v ? new Date(v).toISOString() : null);

export function person(p, sub) {
  if (!p) return h("span", { class: "muted" }, "unbekannt");
  return h("a", { class: "person", href: `#/nutzer/${p.id}` },
    h("img", { class: "av", src: p.avatar_url || null, alt: "" }),
    h("span", {}, h("b", {}, p.display_name || p.username || "ohne Namen"), " ",
      p.is_demo ? h("span", { class: "badge bot" }, "dale Team") : null,
      h("div", { class: "muted" }, sub ?? (p.username ? "@" + p.username : ""))));
}

// Bestätigen-Dialog (ersetzt window.confirm). Mit "typed" muss ein Wort eingetippt werden.
export function confirmBox({ title, text, ok = "Ja", danger = false, typed = null, reason = false }) {
  return new Promise((resolve) => {
    const input = typed ? h("input", { placeholder: typed }) : null;
    const why = reason ? h("input", { placeholder: "Grund (optional, nur fürs Protokoll)" }) : null;
    const close = (v) => { wrap.remove(); resolve(v); };
    const okBtn = h("button", { class: danger ? "danger solid" : "primary", onclick: () => {
      if (typed && input.value.trim() !== typed) { input.focus(); return; }
      close({ reason: why?.value.trim() || null });
    } }, ok);
    const wrap = h("div", { class: "modal-wrap", onclick: (e) => e.target === wrap && close(null) },
      h("div", { class: "modal stack" },
        h("h2", {}, title),
        text ? h("p", { class: "muted" }, text) : null,
        typed ? h("label", { class: "f" }, h("span", {}, `Zum Bestätigen „${typed}“ eintippen`), input) : null,
        why,
        h("div", { class: "row" }, h("span", { class: "spacer" }), h("button", { onclick: () => close(null) }, "Abbrechen"), okBtn)));
    document.body.append(wrap);
    (input || why || okBtn).focus();
  });
}

export function drawer(build) {
  const close = () => { wrap.remove(); document.removeEventListener("keydown", esc); };
  const esc = (e) => e.key === "Escape" && !document.querySelector(".modal-wrap") && close();
  const box = h("div", { class: "drawer" });
  const wrap = h("div", { class: "overlay", onclick: (e) => e.target === wrap && close() }, box);
  document.addEventListener("keydown", esc);
  document.body.append(wrap);
  build(box, close);
  return close;
}

// Ein Säulendiagramm (eine Reihe, eine Farbe) mit Tooltip pro Tag.
export function bars(days, values, label) {
  const W = 300, H = 90, n = values.length, gap = 2;
  const max = Math.max(1, ...values);
  const bw = (W - gap * (n - 1)) / n;
  const tip = h("div", { class: "tip", style: { display: "none" } });
  const svg = s("svg", { viewBox: `0 0 ${W} ${H + 14}`, role: "img", "aria-label": `${label}, letzte 30 Tage` });
  svg.append(s("line", { class: "base", x1: 0, x2: W, y1: H + 0.5, y2: H + 0.5 }));
  values.forEach((v, i) => {
    const bh = v ? Math.max(2, (v / max) * (H - 4)) : 0;
    const x = i * (bw + gap);
    const r = Math.min(4, bw / 2, bh);
    // oben abgerundet, unten gerade auf der Grundlinie
    const path = bh ? `M${x},${H} v${-(bh - r)} q0,${-r} ${r},${-r} h${bw - 2 * r} q${r},0 ${r},${r} v${bh - r} z` : "";
    const bar = s("path", { class: "bar", d: path });
    const hit = s("rect", { class: "hit", x, y: 0, width: bw + gap, height: H,
      onmousemove: (e) => {
        bar.classList.add("hov");
        const [y, m, d] = days[i].split("-");
        tip.textContent = `${d}.${m}.: ${num(v)} ${label}`;
        tip.style.display = "block"; tip.style.left = e.clientX + 12 + "px"; tip.style.top = e.clientY - 30 + "px";
      },
      onmouseleave: () => { bar.classList.remove("hov"); tip.style.display = "none"; } });
    svg.append(bar, hit);
  });
  const lab = (i, anchor) => { const [, m, d] = days[i].split("-"); return s("text", { class: "axis", x: anchor === "end" ? W : 0, y: H + 12, "text-anchor": anchor }, `${d}.${m}.`); };
  svg.append(lab(0, "start"), lab(n - 1, "end"));
  svg.append(s("text", { class: "axis", x: W, y: 8, "text-anchor": "end" }, `max ${num(max)}`));
  document.body.append(tip);
  return svg;
}
