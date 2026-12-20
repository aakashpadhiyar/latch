// Interactive demo. Layouts and drag zones mirror Latch's Rust core (core/src/lib.rs):
// a 24 x 12 grid; target = [col, row, cols, rows], zones = edge cells that trigger it while dragging.
(() => {
  const COLS = 24, ROWS = 12;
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
  const CHIPS = ["Left", "Right", "Top Left", "Bottom Right", "Left Third", "Center Two Thirds", "Maximize", "Restore"];

  const screen = document.getElementById("screen");
  const win = document.getElementById("win");
  const titlebar = document.getElementById("titlebar");
  const preview = document.getElementById("preview");
  const status = document.getElementById("status");
  const chips = document.getElementById("chips");
  if (!screen || !win) return;

  const MENUBAR = 0.06; // fraction of screen height
  const GAP = 0.008;    // visual inset so snapped windows don't touch the bezel
  // Window frame in fractions of the visible area (below the menu bar).
  let frame = { x: 0.18, y: 0.14, w: 0.5, h: 0.62 };
  let saved = null;

  const visible = () => ({ x: 0, y: MENUBAR, w: 1, h: 1 - MENUBAR });

  function place(f, el = win) {
    const v = visible();
    el.style.left = `${(v.x + f.x * v.w) * 100}%`;
    el.style.top = `${(v.y + f.y * v.h) * 100}%`;
    el.style.width = `${f.w * v.w * 100}%`;
    el.style.height = `${f.h * v.h * 100}%`;
  }

  function target(layout) {
    if (layout.special === "center") return { x: (1 - frame.w) / 2, y: (1 - frame.h) / 2, w: frame.w, h: frame.h };
    const [c, r, w, h] = layout.t;
    return { x: c / COLS + GAP, y: r / ROWS + GAP, w: w / COLS - 2 * GAP, h: h / ROWS - 2 * GAP };
  }

  function apply(layout) {
    if (layout.special === "restore") {
      if (!saved) return say("Nothing to restore yet. Snap the window first.");
      frame = saved; saved = null;
    } else {
      if (!saved) saved = { ...frame };
      frame = target(layout);
    }
    place(frame);
    say(`<b>${layout.name}</b> · ${keys(layout)}`);
    highlight(layout.name);
  }

  const keys = (l) => `<kbd>⌃</kbd><kbd>⌥</kbd><kbd>${l.label}</kbd>`;
  const say = (html) => { status.innerHTML = html; };
  const highlight = (name) => chips.querySelectorAll(".chip").forEach((c) => c.classList.toggle("on", c.dataset.name === name));

  // Which layout's drag zone is under the pointer (same rule as latch_hit_test).
  function hit(px, py) {
    const col = Math.min(COLS - 1, Math.max(0, Math.floor(px * COLS)));
    const row = Math.min(ROWS - 1, Math.max(0, Math.floor(py * ROWS)));
    return LAYOUTS.find((l) => l.z && l.z.some(([x, y, w, h]) => col >= x && col < x + w && row >= y && row < y + h));
  }

  // Dragging
  let drag = null;
  titlebar.addEventListener("pointerdown", (e) => {
    e.preventDefault();
    titlebar.setPointerCapture(e.pointerId);
    const r = screen.getBoundingClientRect();
    drag = { sx: e.clientX, sy: e.clientY, start: { ...frame }, r, over: null };
    win.classList.add("dragging");
  });
  titlebar.addEventListener("pointermove", (e) => {
    if (!drag) return;
    const v = visible(), r = drag.r;
    frame = {
      ...frame,
      x: drag.start.x + (e.clientX - drag.sx) / r.width / v.w,
      y: Math.max(0, drag.start.y + (e.clientY - drag.sy) / r.height / v.h),
    };
    place(frame);
    const px = (e.clientX - r.left) / r.width, py = (e.clientY - r.top) / r.height;
    const inside = px >= 0 && px <= 1 && py >= 0 && py <= 1;
    drag.over = inside ? hit(px, py) : null;
    if (drag.over) {
      preview.hidden = false;
      place(target(drag.over), preview);
      say(`Release to snap: <b>${drag.over.name}</b>`);
    } else {
      preview.hidden = true;
      say("Move to an edge or corner to see where the window will go.");
    }
  });
  const endDrag = () => {
    if (!drag) return;
    win.classList.remove("dragging");
    preview.hidden = true;
    if (drag.over) {
      saved = saved || drag.start; // Restore returns to where the window was before it was first snapped
      apply(drag.over);
    } else {
      say("Try dropping the window on an edge or in a corner.");
    }
    drag = null;
  };
  titlebar.addEventListener("pointerup", endDrag);
  titlebar.addEventListener("pointercancel", endDrag);

  // Keyboard: Control + Option, like the app. e.code is used because Option changes e.key on macOS.
  document.addEventListener("keydown", (e) => {
    if (!(e.ctrlKey && e.altKey) || e.metaKey) return;
    const layout = LAYOUTS.find((l) => l.key === e.code);
    if (!layout) return;
    e.preventDefault();
    apply(layout);
  });

  // Shortcut chips
  for (const name of CHIPS) {
    const l = LAYOUTS.find((x) => x.name === name);
    const b = document.createElement("button");
    b.type = "button";
    b.className = "chip";
    b.dataset.name = name;
    b.innerHTML = `${name}<kbd>${l.label}</kbd>`;
    b.addEventListener("click", () => apply(l));
    chips.appendChild(b);
  }

  place(frame);
})();
