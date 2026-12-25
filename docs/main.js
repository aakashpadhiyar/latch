// Interactive demo. Layouts and drag zones mirror Latch's Rust core (core/src/lib.rs):
// a 24 x 12 grid; target = [col, row, cols, rows], zones = edge cells that trigger it while dragging.
// The core's tests read this table line by line, so keep its format.
(() => {
  const LAYOUTS = [
    { name: "Left",              key: "ArrowLeft",  label: "←", t: [0, 0, 12, 12],  z: [[0, 3, 1, 6]] },
    { name: "Right",             key: "ArrowRight", label: "→", t: [12, 0, 12, 12], z: [[23, 3, 1, 6]] },
    { name: "Top",               key: "ArrowUp",    label: "↑", t: [0, 0, 24, 6],   z: [[0, 1, 1, 2], [23, 1, 1, 2]] },
    { name: "Bottom",            key: "ArrowDown",  label: "↓", t: [0, 6, 24, 6],   z: [[0, 9, 1, 2], [23, 9, 1, 2]] },
    { name: "Top Left",          key: "KeyU",       label: "U", t: [0, 0, 12, 6],   z: [[0, 0, 1, 1]] },
    { name: "Top Right",         key: "KeyI",       label: "I", t: [12, 0, 12, 6],  z: [[23, 0, 1, 1]] },
    { name: "Bottom Left",       key: "KeyJ",       label: "J", t: [0, 6, 12, 6],   z: [[0, 11, 1, 1]] },
    { name: "Bottom Right",      key: "KeyK",       label: "K", t: [12, 6, 12, 6],  z: [[23, 11, 1, 1]] },
    { name: "Left Third",        key: "KeyD",       label: "D", t: [0, 0, 8, 12],   z: [[1, 11, 6, 1]] },
    { name: "Center Third",      key: "KeyF",       label: "F", t: [8, 0, 8, 12],   z: [[9, 11, 6, 1]] },
    { name: "Right Third",       key: "KeyG",       label: "G", t: [16, 0, 8, 12],  z: [[17, 11, 6, 1]] },
    { name: "Left Two Thirds",   key: "KeyE",       label: "E", t: [0, 0, 16, 12],  z: [[7, 11, 2, 1]] },
    { name: "Center Two Thirds", key: "KeyR",       label: "R", t: [4, 0, 16, 12],  z: [[11, 10, 2, 1]] },
    { name: "Right Two Thirds",  key: "KeyT",       label: "T", t: [8, 0, 16, 12],  z: [[15, 11, 2, 1]] },
    { name: "Maximize",          key: "Enter",      label: "↩", t: [0, 0, 24, 12],  z: [[1, 0, 22, 1]] },
    { name: "Center",            key: "KeyC",       label: "C", special: "center" },
    { name: "Restore",           key: "Backspace",  label: "⌫", special: "restore" },
  ];
  // Portrait displays: same slots and keys on a 12 x 24 grid (table V in the core).
  const V = [
    ["Left", [0, 0, 6, 24], [[1, 23, 5, 1]]], ["Right", [6, 0, 6, 24], [[6, 23, 5, 1]]],
    ["Top", [0, 0, 12, 12], [[0, 1, 1, 4], [11, 1, 1, 4]]], ["Bottom", [0, 12, 12, 12], [[0, 19, 1, 4], [11, 19, 1, 4]]],
    ["Top Left", [0, 0, 6, 12], [[0, 0, 1, 1]]], ["Top Right", [6, 0, 6, 12], [[11, 0, 1, 1]]],
    ["Bottom Left", [0, 12, 6, 12], [[0, 23, 1, 1]]], ["Bottom Right", [6, 12, 6, 12], [[11, 23, 1, 1]]],
    ["Top Third", [0, 0, 12, 8], [[0, 5, 1, 3], [11, 5, 1, 3]]], ["Center Third", [0, 8, 12, 8], [[0, 10, 1, 4], [11, 10, 1, 4]]],
    ["Bottom Third", [0, 16, 12, 8], [[0, 16, 1, 3], [11, 16, 1, 3]]], ["Top Two Thirds", [0, 0, 12, 16], [[0, 8, 1, 2], [11, 8, 1, 2]]],
    ["Center Two Thirds", [0, 4, 12, 16], [[1, 11, 1, 2], [10, 11, 1, 2]]], ["Bottom Two Thirds", [0, 8, 12, 16], [[0, 14, 1, 2], [11, 14, 1, 2]]],
    ["Maximize", [0, 0, 12, 24], [[1, 0, 10, 1]]],
  ];
  const WHERE = [
    ["Left edge", "Right edge", "High on a side edge", "Low on a side edge", "Top left corner", "Top right corner", "Bottom left corner", "Bottom right corner", "Bottom edge, left", "Bottom edge, middle", "Bottom edge, right", "Between the thirds", "Just above the bottom middle", "Between the thirds", "Top edge", "", ""],
    ["Bottom edge, left", "Bottom edge, right", "High on a side edge", "Low on a side edge", "Top left corner", "Top right corner", "Bottom left corner", "Bottom right corner", "Side edge, upper", "Side edge, middle", "Side edge, lower", "Between the thirds", "Just inside a side edge, middle", "Between the thirds", "Top edge", "", ""],
  ];
  const tables = [LAYOUTS, LAYOUTS.map((l, i) => V[i] ? { ...l, name: V[i][0], t: V[i][1], z: V[i][2] } : l)];
  const GRID = [[24, 12], [12, 24]];
  const $ = (id) => document.getElementById(id);
  const phone = matchMedia("(max-width: 700px)"), calm = matchMedia("(prefers-reduced-motion: reduce)");
  const kbd = (l) => `<kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>${l.label}</kbd>`;

  /* ---------- the desktop ---------- */
  const stage = $("stage"), ghost = $("ghost"), status = $("status"), keys = $("keys");
  const GAP = 7; // px around snapped windows, so the wallpaper shows between them
  const wins = [
    { el: $("pitch"), f: { x: .14, y: .1, w: .56, h: .72 }, saved: null },
    { el: $("notes"), f: { x: .6, y: .34, w: .32, h: .52 }, saved: null },
  ];
  let active = wins[0], axis = 0, buttons = [];

  function place(el, f) {
    const s = { left: f.x, top: f.y, width: f.w, height: f.h };
    for (const k in s) el.style[k] = s[k] * 100 + "%";
  }
  function box(l, f) {
    if (l.special === "center") return { x: (1 - f.w) / 2, y: (1 - f.h) / 2, w: f.w, h: f.h };
    const [c, r, w, h] = l.t, [C, R] = GRID[axis], gx = GAP / stage.clientWidth, gy = GAP / stage.clientHeight;
    return { x: c / C + gx, y: r / R + gy, w: w / C - 2 * gx, h: h / R - 2 * gy };
  }
  function front(w) {
    active = w;
    wins.forEach((o) => o.el.classList.toggle("front", o === w));
  }
  const light = (i) => buttons.forEach((b, j) => b.classList.toggle("on", i === j));

  function snap(w, i, quiet) {
    const l = tables[axis][i];
    if (l.special === "restore") {
      if (!w.saved) { status.textContent = "Nothing to restore yet. Snap the window first."; return; }
      w.f = w.saved; w.saved = null;
    } else {
      w.saved ||= { ...w.f };
      w.f = box(l, w.f);
    }
    w.el.classList.add("go");
    place(w.el, w.f);
    light(i);
    if (!quiet) status.innerHTML = `${l.name} &nbsp;${kbd(l)}`;
  }

  // same rule as latch_hit_test in the core
  function hit(px, py) {
    const [C, R] = GRID[axis], col = Math.min(C - 1, Math.floor(px * C)), row = Math.min(R - 1, Math.floor(py * R));
    return px < 0 || py < 0 || px > 1 || py > 1 ? -1 : tables[axis].findIndex((l) => l.z?.some(([x, y, w, h]) => col >= x && col < x + w && row >= y && row < y + h));
  }

  for (const w of wins) {
    const bar = w.el.querySelector(".bar");
    let d = null;
    w.el.addEventListener("pointerdown", () => front(w));
    bar.addEventListener("pointerdown", (e) => {
      if (w.el.id === "pitch" && phone.matches) return;
      bar.setPointerCapture(e.pointerId);
      cancelIntro();
      w.el.classList.remove("go");
      const r = stage.getBoundingClientRect(), b = w.el.getBoundingClientRect(), o = stage.clientLeft;
      // pick a snapped window up at its old size, keeping the pointer on the title bar (as the app does)
      const size = w.saved && d === null ? { w: w.saved.w, h: w.saved.h } : { w: w.f.w, h: w.f.h };
      const grab = (e.clientX - b.x) / b.width;
      d = { r, o, over: -1, moved: false, sx: e.clientX, sy: e.clientY, size, grab, dy: e.clientY - b.y, from: { ...w.f } };
    });
    bar.addEventListener("pointermove", (e) => {
      if (!d || (!d.moved && Math.hypot(e.clientX - d.sx, e.clientY - d.sy) < 4)) return;
      d.moved = true;
      const W = stage.clientWidth, H = stage.clientHeight, px = (e.clientX - d.r.x - d.o) / W, py = (e.clientY - d.r.y - d.o) / H;
      w.f = { x: px - d.grab * d.size.w, y: Math.max(0, py - d.dy / H), ...d.size };
      place(w.el, w.f);
      d.over = hit(px, py);
      ghost.hidden = d.over < 0;
      if (d.over >= 0) { place(ghost, box(tables[axis][d.over], w.f)); status.textContent = `Let go: ${tables[axis][d.over].name}`; }
      else status.textContent = "Drag to an edge or a corner.";
      light(d.over);
    });
    const end = () => {
      if (!d) return;
      ghost.hidden = true;
      if (d.moved) {
        const was = w.saved || d.from;
        w.saved = null;
        if (d.over >= 0) { w.saved = was; snap(w, d.over); }
      }
      d = null;
    };
    bar.addEventListener("pointerup", end);
    bar.addEventListener("pointercancel", end);
  }

  function drawKeys() {
    const [C, R] = GRID[axis], u = axis ? 1.25 : 40 / 24, W = C * (axis ? 22 / 12 : u), H = R * (axis ? 30 / 24 : 26 / 12);
    keys.innerHTML = tables[axis].map((l) => {
      const r = l.t ? l.t.map((n, i) => n * (i % 2 ? H / R : W / C)) : l.special === "center" ? [W * .25, H * .25, W * .5, H * .5] : [W * .12, H * .3, W * .5, H * .5];
      return `<button type="button" aria-label="${l.name}, Control Option ${l.label}" title="${l.name}"><svg viewBox="0 0 ${W} ${H}" aria-hidden="true"><rect width="${W}" height="${H}" rx="3"/><rect x="${r[0] + 2.4}" y="${r[1] + 2.4}" width="${r[2] - 4.8}" height="${r[3] - 4.8}" rx="1.4"/></svg>${l.label}</button>`;
    }).join("");
    buttons = [...keys.children];
  }
  keys.addEventListener("click", (e) => {
    const i = buttons.indexOf(e.target.closest("button"));
    if (i < 0) return;
    cancelIntro();
    snap(active, i);
  });
  // e.code, because Option changes e.key on macOS
  document.addEventListener("keydown", (e) => {
    if (!(e.ctrlKey && e.altKey) || e.metaKey) return;
    const i = LAYOUTS.findIndex((l) => l.key === e.code);
    if (i < 0) return;
    e.preventDefault();
    cancelIntro();
    snap(active, i);
  });

  // Opening: the two windows snap side by side, once.
  let timers = [];
  const cancelIntro = () => { timers.forEach(clearTimeout); timers = []; };
  function start() {
    cancelIntro();
    axis = +phone.matches;
    drawKeys();
    wins[0].f = { x: .14, y: .1, w: .56, h: .72 };
    wins[1].f = axis ? { x: .1, y: .16, w: .8, h: .58 } : { x: .6, y: .34, w: .32, h: .52 };
    wins.forEach((w) => { w.saved = null; w.el.classList.remove("go"); place(w.el, w.f); });
    front(wins[axis]);
    if (axis) return;
    const tidy = [() => { snap(wins[0], 11, true); }, () => { front(wins[1]); snap(wins[1], 10, true); }];
    if (calm.matches) tidy.forEach((f) => f());
    else timers = tidy.map((f, i) => setTimeout(f, 650 + i * 520));
  }
  phone.addEventListener("change", start);
  start();

  /* ---------- drop zones and shortcut list ---------- */
  const map = $("map"), target = $("target"), rows = $("rows"), label = $("mapLabel");
  let side = 0;
  function drawMap(i = 0) {
    const [C, R] = GRID[side], pct = ([x, y, w, h]) => `left:${x / C * 100}%;top:${y / R * 100}%;width:${w / C * 100}%;height:${h / R * 100}%`;
    map.classList.toggle("tall", side === 1);
    map.querySelectorAll(".z").forEach((z) => z.remove());
    tables[side].forEach((l, j) => l.z?.forEach((z) => map.insertAdjacentHTML("beforeend", `<span class="z" data-i="${j}" style="${pct(z)}"></span>`)));
    rows.innerHTML = tables[side].map((l, j) => `<tr data-i="${j}"><th scope="row">${l.name}</th><td><kbd>${l.label}</kbd></td><td>${WHERE[side][j]}</td></tr>`).join("")
      + `<tr><th scope="row">Next or previous display</th><td><kbd>⌘</kbd> <kbd>→</kbd> <kbd>←</kbd></td><td></td></tr>`;
    showOnMap(i);
  }
  function showOnMap(i) {
    const l = tables[side][i];
    if (!l?.t) return;
    const [C, R] = GRID[side], [x, y, w, h] = l.t;
    place(target, { x: x / C + .012, y: y / R + .018, w: w / C - .024, h: h / R - .036 });
    map.querySelectorAll(".z").forEach((z) => z.classList.toggle("on", +z.dataset.i === i));
    rows.querySelectorAll("tr").forEach((r) => r.classList.toggle("on", +r.dataset.i === i));
    label.textContent = l.name;
  }
  for (const el of [map, rows]) for (const ev of ["pointerover", "pointerdown"]) el.addEventListener(ev, (e) => { const t = e.target.closest("[data-i]"); if (t) showOnMap(+t.dataset.i); });
  document.querySelector(".turn").addEventListener("click", (e) => {
    const b = e.target.closest("button");
    if (!b) return;
    side = +b.dataset.axis;
    document.querySelectorAll(".turn button").forEach((o) => o.setAttribute("aria-pressed", o === b));
    drawMap(8);
  });
  drawMap();

  /* ---------- two displays: same relative place and size, like latch_map ---------- */
  const pair = $("pair"), moving = $("moving");
  let on = 0;
  function put() {
    const s = pair.children[on], b = 7, W = s.clientWidth, H = s.clientHeight;
    Object.assign(moving.style, { left: s.offsetLeft + b + W * .5 + 4 + "px", top: s.offsetTop + b + 5 + "px", width: W * .5 - 9 + "px", height: H - 10 + "px" });
  }
  $("throw").addEventListener("click", () => { on ^= 1; put(); });
  document.addEventListener("keydown", (e) => { if (e.ctrlKey && e.altKey && e.metaKey && /Arrow(Left|Right)/.test(e.code)) { e.preventDefault(); on ^= 1; put(); } });
  new ResizeObserver(put).observe(pair);
})();
