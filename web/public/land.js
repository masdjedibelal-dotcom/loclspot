// Effekte der Landingpage. Ohne JS bleibt alles lesbar.
(() => {
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const mobile = matchMedia("(max-width: 900px)").matches;

  // Einblenden beim Scrollen (.rv, Fächer, Karte, Wortmarke)
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) { e.target.classList.add("in"); io.unobserve(e.target); } }), { threshold: 0.2 });
  document.querySelectorAll(".rv, .fan, .t1, .wordmark").forEach((el) => io.observe(el));

  // Statement: Wörter einzeln aufleuchten lassen, je nach Scrollposition
  const st = document.querySelector(".statement p");
  if (st) {
    const parts = [];
    st.childNodes.forEach((n) => {
      if (n.nodeType === 3) n.textContent.split(/(\s+)/).forEach((t) => parts.push(t.trim() ? `<span class="w">${t}</span>` : t));
      else parts.push(`<span class="w">${n.outerHTML}</span>`);
    });
    st.innerHTML = parts.join("");
    const ws = [...st.querySelectorAll(".w")];
    const lightUp = () => {
      const r = st.getBoundingClientRect();
      const p = Math.min(Math.max((innerHeight * 0.85 - r.top) / (r.height + innerHeight * 0.35), 0), 1);
      const n = Math.round(p * ws.length);
      ws.forEach((w, i) => w.classList.toggle("on", reduce || i < n));
    };
    addEventListener("scroll", lightUp, { passive: true }); lightUp();
  }

  // Sticky-Story: aktiver Schritt bestimmt den Handy-Bildschirm
  const steps = [...document.querySelectorAll(".steps2 > div")];
  const screens = [...document.querySelectorAll(".screen")];
  if (mobile) {
    // Auf dem Handy steht der passende Bildschirm direkt im Schritt
    steps.forEach((s, i) => { const c = screens[i]?.cloneNode(true); if (c) { c.classList.add("on", "inline"); s.prepend(c); } s.classList.add("on"); });
  } else {
    const so = new IntersectionObserver((es) => es.forEach((e) => {
      if (!e.isIntersecting) return;
      const i = steps.indexOf(e.target);
      steps.forEach((s, j) => s.classList.toggle("on", j === i));
      screens.forEach((s, j) => s.classList.toggle("on", j === i));
    }), { rootMargin: "-45% 0px -45% 0px" });
    steps.forEach((s) => so.observe(s));
  }

  // Für wen: Reiter
  const tabs = [...document.querySelectorAll(".tabs button")];
  tabs.forEach((b) => b.addEventListener("click", () => {
    tabs.forEach((t) => t.setAttribute("aria-selected", String(t === b)));
    document.querySelectorAll(".pane").forEach((p) => p.classList.toggle("on", p.dataset.p === b.dataset.p));
  }));

  // Bento: 3D-Neigung + Lichtkegel folgt der Maus
  if (!reduce && matchMedia("(hover: hover)").matches) {
    document.querySelectorAll(".tile").forEach((t) => {
      t.addEventListener("pointermove", (e) => {
        const r = t.getBoundingClientRect(), x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
        t.style.setProperty("--mx", `${x * 100}%`); t.style.setProperty("--my", `${y * 100}%`);
        t.style.transform = `perspective(900px) rotateX(${(0.5 - y) * 6}deg) rotateY(${(x - 0.5) * 8}deg)`;
      });
      t.addEventListener("pointerleave", () => { t.style.transform = ""; });
    });
    // Magnetischer Knopf
    document.querySelectorAll(".magnet").forEach((b) => {
      b.addEventListener("pointermove", (e) => { const r = b.getBoundingClientRect(); b.style.transform = `translate(${(e.clientX - r.left - r.width / 2) * 0.25}px, ${(e.clientY - r.top - r.height / 2) * 0.35}px)`; });
      b.addEventListener("pointerleave", () => { b.style.transform = ""; });
    });
  }

  // Sticker: Parallax zur Maus und mit der Maus/dem Finger verschiebbar
  const stickers = [...document.querySelectorAll(".sticker")];
  const off = new Map(stickers.map((s) => [s, { x: 0, y: 0, px: 0, py: 0 }]));
  const apply = (s) => { const o = off.get(s); s.style.transform = `translate(${o.x + o.px}px, ${o.y + o.py}px) rotate(${s.dataset.r || 0}deg)`; };
  stickers.forEach(apply);
  if (!reduce) addEventListener("pointermove", (e) => {
    const cx = e.clientX / innerWidth - 0.5, cy = e.clientY / innerHeight - 0.5;
    stickers.forEach((s, i) => { const o = off.get(s); if (s.classList.contains("dragging")) return; const d = 14 + (i % 3) * 12; o.px = -cx * d; o.py = -cy * d; apply(s); });
  }, { passive: true });
  stickers.forEach((s) => {
    s.addEventListener("pointerdown", (e) => {
      e.preventDefault(); s.setPointerCapture(e.pointerId); s.classList.add("dragging");
      const o = off.get(s), sx = e.clientX - o.x, sy = e.clientY - o.y;
      const move = (ev) => { o.x = ev.clientX - sx; o.y = ev.clientY - sy; apply(s); };
      const up = () => { s.classList.remove("dragging"); s.removeEventListener("pointermove", move); s.removeEventListener("pointerup", up); };
      s.addEventListener("pointermove", move); s.addEventListener("pointerup", up);
    });
  });

  // Sticker-Konfetti am Schluss-Knopf
  const icons = ["cafe", "sport", "bar", "event", "friends", "activity", "check", "nightlife"];
  document.querySelectorAll("[data-confetti]").forEach((btn) => {
    const box = btn.closest("section");
    const burst = () => {
      if (reduce) return;
      const r = btn.getBoundingClientRect(), b = box.getBoundingClientRect();
      for (let i = 0; i < 10; i++) {
        const img = document.createElement("img");
        img.src = `/icons/${icons[i % icons.length]}.svg`; img.className = "confetti"; img.alt = "";
        img.style.left = `${r.left - b.left + r.width / 2 - 23}px`; img.style.top = `${r.top - b.top - 10}px`;
        box.appendChild(img);
        const a = -Math.PI / 2 + (Math.random() - 0.5) * 2.2, v = 160 + Math.random() * 160;
        img.animate([{ transform: "translate(0,0) rotate(0) scale(.4)", opacity: 1 },
          { transform: `translate(${Math.cos(a) * v}px, ${Math.sin(a) * v}px) rotate(${(Math.random() - 0.5) * 220}deg) scale(1)`, opacity: 1, offset: 0.6 },
          { transform: `translate(${Math.cos(a) * v * 1.2}px, ${Math.sin(a) * v + 140}px) rotate(${(Math.random() - 0.5) * 300}deg) scale(.9)`, opacity: 0 }],
          { duration: 1300 + Math.random() * 400, easing: "cubic-bezier(.2,.7,.3,1)" }).onfinish = () => img.remove();
      }
    };
    btn.addEventListener("mouseenter", burst);
    btn.addEventListener("focus", burst);
  });
})();

// Warteliste für andere Städte (Belal 15.12.): ohne Neuladen absenden.
// Ohne JavaScript geht das Formular normal an /api/warteliste und kommt mit
// ?warteliste=ok|fehler zurück.
(() => {
  const form = document.querySelector("form[data-waitlist]");
  if (!form) return;
  const msg = form.querySelector(".wl-msg");
  const show = (ok, text) => { msg.textContent = text; msg.className = "wl-msg " + (ok ? "ok" : "err"); };
  const back = new URLSearchParams(location.search).get("warteliste");
  if (back === "ok") show(true, "Danke! Du stehst auf der Liste.");
  if (back === "fehler") show(false, "Hat nicht geklappt. Versuch es bitte nochmal.");
  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    const btn = form.querySelector("button");
    btn.disabled = true;
    try {
      const r = await fetch(form.action, { method: "POST", body: new FormData(form), headers: { Accept: "application/json" } });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || "Fehler");
      show(true, `Danke! Wir sagen dir Bescheid, sobald dale in ${form.city.value.trim()} startet.`);
      form.reset();
    } catch (err) {
      show(false, err.message && err.message !== "Fehler" ? err.message : "Hat nicht geklappt. Versuch es bitte nochmal.");
    }
    btn.disabled = false;
  });
})();

// Aussprache anhören: spanische Stimme des Geräts sagt "dale". Ohne spanische Stimme bleibt der Knopf versteckt.
(() => {
  const btn = document.querySelector(".say-play");
  const synth = window.speechSynthesis;
  if (!btn || !synth || typeof SpeechSynthesisUtterance === "undefined") return;
  const pick = () => synth.getVoices().find((v) => /^es(-|_|$)/i.test(v.lang));
  const show = () => { if (pick()) btn.hidden = false; };
  show();
  synth.addEventListener?.("voiceschanged", show);
  btn.addEventListener("click", () => {
    const u = new SpeechSynthesisUtterance("¡dale!");
    const v = pick();
    if (v) { u.voice = v; u.lang = v.lang; } else u.lang = "es-ES";
    u.rate = 0.9;
    synth.cancel();
    synth.speak(u);
  });
})();
