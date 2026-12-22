//! Window-layout core: command table, grid geometry, drag hit-testing.
//! Coordinates are top-left origin (Accessibility API space). Exposed over C ABI (see latch.h).
use std::ffi::{c_char, CStr};

#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct LRect { pub x: f64, pub y: f64, pub w: f64, pub h: f64 }

#[repr(C)]
pub struct LCommand { pub name: *const c_char, pub kind: u32, pub key: u32, pub mods: u32 }

const GRID: u32 = 0;
const DIVIDER: u32 = 1;
const NEXT: u32 = 2;
const PREV: u32 = 3;
const CENTER: u32 = 4;
const RESTORE: u32 = 5;
// Carbon modifiers: control 4096, option 2048, command 256.
const CO: u32 = 4096 | 2048;
const CCO: u32 = CO | 256;

struct Cmd { name: &'static CStr, kind: u32, key: u32, mods: u32, target: [u32; 4], act: &'static [[u32; 4]] }

const fn g(name: &'static CStr, target: [u32; 4], act: &'static [[u32; 4]], key: u32) -> Cmd {
    Cmd { name, kind: GRID, key, mods: CO, target, act }
}
const fn s(name: &'static CStr, kind: u32, key: u32, mods: u32) -> Cmd {
    Cmd { name, kind, key, mods, target: [0; 4], act: &[] }
}
const DIV: Cmd = s(c"", DIVIDER, 0, 0);

// [col, row, cols, rows] on a 24x12 grid (landscape screens).
static H: [Cmd; 24] = [
    g(c"Left", [0, 0, 12, 12], &[[0, 3, 1, 6]], 123),
    g(c"Right", [12, 0, 12, 12], &[[23, 3, 1, 6]], 124),
    g(c"Top", [0, 0, 24, 6], &[[0, 1, 1, 2], [23, 1, 1, 2]], 126),
    g(c"Bottom", [0, 6, 24, 6], &[[0, 9, 1, 2], [23, 9, 1, 2]], 125),
    DIV,
    g(c"Top Left", [0, 0, 12, 6], &[[0, 0, 1, 1]], 32),
    g(c"Top Right", [12, 0, 12, 6], &[[23, 0, 1, 1]], 34),
    g(c"Bottom Left", [0, 6, 12, 6], &[[0, 11, 1, 1]], 38),
    g(c"Bottom Right", [12, 6, 12, 6], &[[23, 11, 1, 1]], 40),
    DIV,
    g(c"Left Third", [0, 0, 8, 12], &[[1, 11, 6, 1]], 2),
    g(c"Center Third", [8, 0, 8, 12], &[[9, 11, 6, 1]], 3),
    g(c"Right Third", [16, 0, 8, 12], &[[17, 11, 6, 1]], 5),
    DIV,
    g(c"Left Two Thirds", [0, 0, 16, 12], &[[7, 11, 2, 1]], 14),
    g(c"Center Two Thirds", [4, 0, 16, 12], &[[11, 10, 2, 1]], 15),
    g(c"Right Two Thirds", [8, 0, 16, 12], &[[15, 11, 2, 1]], 17),
    DIV,
    s(c"Next Display", NEXT, 124, CCO),
    s(c"Previous Display", PREV, 123, CCO),
    DIV,
    g(c"Maximize", [0, 0, 24, 12], &[[1, 0, 22, 1]], 36),
    s(c"Center", CENTER, 8, CO),
    s(c"Restore", RESTORE, 51, CO),
];

// 12x24 grid (portrait screens). Same slots/shortcuts as H, so index i means the same hotkey.
static V: [Cmd; 24] = [
    g(c"Left", [0, 0, 6, 24], &[[1, 23, 5, 1]], 123),
    g(c"Right", [6, 0, 6, 24], &[[6, 23, 5, 1]], 124),
    g(c"Top", [0, 0, 12, 12], &[[0, 1, 1, 4], [11, 1, 1, 4]], 126),
    g(c"Bottom", [0, 12, 12, 12], &[[0, 19, 1, 4], [11, 19, 1, 4]], 125),
    DIV,
    g(c"Top Left", [0, 0, 6, 12], &[[0, 0, 1, 1]], 32),
    g(c"Top Right", [6, 0, 6, 12], &[[11, 0, 1, 1]], 34),
    g(c"Bottom Left", [0, 12, 6, 12], &[[0, 23, 1, 1]], 38),
    g(c"Bottom Right", [6, 12, 6, 12], &[[11, 23, 1, 1]], 40),
    DIV,
    g(c"Top Third", [0, 0, 12, 8], &[[0, 5, 1, 3], [11, 5, 1, 3]], 2),
    g(c"Center Third", [0, 8, 12, 8], &[[0, 10, 1, 4], [11, 10, 1, 4]], 3),
    g(c"Bottom Third", [0, 16, 12, 8], &[[0, 16, 1, 3], [11, 16, 1, 3]], 5),
    DIV,
    g(c"Top Two Thirds", [0, 0, 12, 16], &[[0, 8, 1, 2], [11, 8, 1, 2]], 14),
    g(c"Center Two Thirds", [0, 4, 12, 16], &[[1, 11, 1, 2], [10, 11, 1, 2]], 15),
    g(c"Bottom Two Thirds", [0, 8, 12, 16], &[[0, 14, 1, 2], [11, 14, 1, 2]], 17),
    DIV,
    s(c"Next Display", NEXT, 124, CCO),
    s(c"Previous Display", PREV, 123, CCO),
    DIV,
    g(c"Maximize", [0, 0, 12, 24], &[[1, 0, 10, 1]], 36),
    s(c"Center", CENTER, 8, CO),
    s(c"Restore", RESTORE, 51, CO),
];

fn table(axis: u32) -> &'static [Cmd] { if axis == 1 { &V } else { &H } }
fn dims(axis: u32) -> (f64, f64) { if axis == 1 { (12., 24.) } else { (24., 12.) } }
fn cmd(axis: u32, i: u32) -> &'static Cmd { table(axis).get(i as usize).unwrap_or(&DIV) }

/// 0 = horizontal (landscape), 1 = vertical (portrait).
#[no_mangle]
pub extern "C" fn latch_axis(screen: LRect) -> u32 { (screen.h > screen.w) as u32 }

#[no_mangle]
pub extern "C" fn latch_count(axis: u32) -> u32 { table(axis).len() as u32 }

#[no_mangle]
pub extern "C" fn latch_command(axis: u32, i: u32) -> LCommand {
    let c = cmd(axis, i);
    LCommand { name: c.name.as_ptr(), kind: c.kind, key: c.key, mods: c.mods }
}

/// Grid cells of command i's target (out = [col,row,cols,rows]). False if not a grid command.
/// # Safety
/// `out` must point to 4 writable u32.
#[no_mangle]
pub unsafe extern "C" fn latch_target_cells(axis: u32, i: u32, out: *mut u32) -> bool {
    let c = cmd(axis, i);
    if c.kind != GRID { return false; }
    std::ptr::copy_nonoverlapping(c.target.as_ptr(), out, 4);
    true
}

/// j-th drag activation segment of command i. False when j is past the end.
/// # Safety
/// `out` must point to 4 writable u32.
#[no_mangle]
pub unsafe extern "C" fn latch_act_cells(axis: u32, i: u32, j: u32, out: *mut u32) -> bool {
    match cmd(axis, i).act.get(j as usize) {
        Some(a) => { std::ptr::copy_nonoverlapping(a.as_ptr(), out, 4); true }
        None => false,
    }
}

/// Window frame for grid command i inside the screen's visible frame.
#[no_mangle]
pub extern "C" fn latch_frame(axis: u32, i: u32, v: LRect) -> LRect {
    let (cols, rows) = dims(axis);
    let [c, r, w, h] = cmd(axis, i).target.map(|n| n as f64);
    let x0 = (v.x + v.w * c / cols).round();
    let x1 = (v.x + v.w * (c + w) / cols).round();
    let y0 = (v.y + v.h * r / rows).round();
    let y1 = (v.y + v.h * (r + h) / rows).round();
    LRect { x: x0, y: y0, w: x1 - x0, h: y1 - y0 }
}

/// Which command's drag activation area contains the cursor, or -1.
#[no_mangle]
pub extern "C" fn latch_hit_test(axis: u32, s: LRect, px: f64, py: f64) -> i32 {
    if s.w <= 0. || s.h <= 0. || px < s.x || py < s.y || px > s.x + s.w || py > s.y + s.h { return -1; }
    let (cols, rows) = dims(axis);
    let col = ((px - s.x) / s.w * cols).floor().clamp(0., cols - 1.) as u32;
    let row = ((py - s.y) / s.h * rows).floor().clamp(0., rows - 1.) as u32;
    table(axis)
        .iter()
        .position(|c| c.act.iter().any(|&[x, y, w, h]| col >= x && col < x + w && row >= y && row < y + h))
        .map_or(-1, |i| i as i32)
}

/// Keep window size (clamped to screen), center it in the visible frame.
#[no_mangle]
pub extern "C" fn latch_center(win: LRect, v: LRect) -> LRect {
    let (w, h) = (win.w.min(v.w), win.h.min(v.h));
    LRect { x: (v.x + (v.w - w) / 2.).round(), y: (v.y + (v.h - h) / 2.).round(), w, h }
}

/// The app refused the target size (min/max size). Align the actual size flush
/// with whichever target edge touches the screen edge, else center it in the target; keep it on screen.
#[no_mangle]
pub extern "C" fn latch_fit(t: LRect, w: f64, h: f64, v: LRect) -> LRect {
    fn axis(t0: f64, tl: f64, len: f64, v0: f64, vl: f64) -> f64 {
        let (at_start, at_end) = ((t0 - v0).abs() < 1., (t0 + tl - v0 - vl).abs() < 1.);
        let p = match (at_start, at_end) {
            (true, false) => t0,
            (false, true) => t0 + tl - len,
            _ => t0 + (tl - len) / 2.,
        };
        p.min(v0 + vl - len).max(v0).round()
    }
    LRect { x: axis(t.x, t.w, w, v.x, v.w), y: axis(t.y, t.h, h, v.y, v.h), w, h }
}

/// Move a window to another display, keeping its relative position and size.
#[no_mangle]
pub extern "C" fn latch_map(r: LRect, from: LRect, to: LRect) -> LRect {
    if from.w <= 0. || from.h <= 0. { return r; }
    let (sx, sy) = (to.w / from.w, to.h / from.h);
    LRect {
        x: (to.x + (r.x - from.x) * sx).round(),
        y: (to.y + (r.y - from.y) * sy).round(),
        w: (r.w * sx).round(),
        h: (r.h * sy).round(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const SCREEN: LRect = LRect { x: 0., y: 0., w: 1440., h: 900. };
    const VIS: LRect = LRect { x: 0., y: 25., w: 1440., h: 875. };
    fn idx(axis: u32, name: &str) -> u32 {
        table(axis).iter().position(|c| c.name.to_str().unwrap() == name).unwrap() as u32
    }

    #[test]
    fn frames() {
        assert_eq!(latch_frame(0, idx(0, "Left"), VIS), LRect { x: 0., y: 25., w: 720., h: 875. });
        assert_eq!(latch_frame(0, idx(0, "Bottom Right"), VIS), LRect { x: 720., y: 463., w: 720., h: 437. });
        assert_eq!(latch_frame(0, idx(0, "Center Two Thirds"), VIS).x, 240.);
        assert_eq!(latch_frame(1, idx(1, "Bottom Third"), LRect { x: 0., y: 0., w: 900., h: 1440. }).y, 960.);
    }

    #[test]
    fn hit_test() {
        assert_eq!(latch_hit_test(0, SCREEN, 1., 1.), idx(0, "Top Left") as i32);
        assert_eq!(latch_hit_test(0, SCREEN, 1440., 900.), idx(0, "Bottom Right") as i32);
        assert_eq!(latch_hit_test(0, SCREEN, 700., 0.), idx(0, "Maximize") as i32);
        assert_eq!(latch_hit_test(0, SCREEN, 0., 450.), idx(0, "Left") as i32);
        assert_eq!(latch_hit_test(0, SCREEN, 700., 450.), -1);
        assert_eq!(latch_hit_test(0, SCREEN, -5., 450.), -1);
    }

    #[test]
    fn tables_share_slots() {
        for (h, v) in H.iter().zip(V.iter()) { assert_eq!((h.kind, h.key, h.mods), (v.kind, v.key, v.mods)); }
    }

    #[test]
    fn fit_constrained_windows() {
        let right = latch_frame(0, idx(0, "Right"), VIS); // x 720, w 720
        // too wide (min width 925): flush to right screen edge
        assert_eq!(latch_fit(right, 925., 875., VIS).x, 1440. - 925.);
        // too narrow (max width 500): flush right, not stuck at left of slot
        assert_eq!(latch_fit(right, 500., 875., VIS).x, 940.);
        // left half, too narrow: stays at left edge
        assert_eq!(latch_fit(latch_frame(0, idx(0, "Left"), VIS), 500., 875., VIS).x, 0.);
        // center third, too narrow: centered in the slot
        let c = latch_frame(0, idx(0, "Center Third"), VIS);
        assert_eq!(latch_fit(c, 300., 875., VIS).x, 480. + 90.);
        // fixed height in a bottom slot: flush to bottom
        let b = latch_frame(0, idx(0, "Bottom"), VIS);
        assert_eq!(latch_fit(b, 1440., 300., VIS).y, 900. - 300.);
    }

    #[test]
    fn center_and_map() {
        assert_eq!(latch_center(LRect { x: 0., y: 0., w: 400., h: 2000. }, VIS), LRect { x: 520., y: 25., w: 400., h: 875. });
        let to = LRect { x: 1440., y: 0., w: 2880., h: 1800. };
        assert_eq!(latch_map(LRect { x: 720., y: 0., w: 720., h: 900. }, SCREEN, to), LRect { x: 2880., y: 0., w: 1440., h: 1800. });
    }

    const SIZES: [(f64, f64, f64, f64); 8] = [
        (0., 0., 1440., 900.), (0., 25., 1440., 875.), (3., 25., 1437., 871.), (0., 33., 1511., 944.),
        (-1920., -180., 1920., 1080.), (0., 0., 2559., 1415.), (10., 10., 1001., 1001.), (0., 0., 800., 600.),
    ];
    fn names(axis: u32) -> Vec<String> {
        table(axis).iter().map(|c| c.name.to_str().unwrap().to_string()).collect()
    }

    #[test]
    fn zones_never_overlap() {
        for axis in 0..2u32 {
            let (cols, rows) = dims(axis);
            for col in 0..cols as u32 {
                for row in 0..rows as u32 {
                    let n = table(axis).iter().filter(|c| c.act.iter().any(|&[x, y, w, h]| col >= x && col < x + w && row >= y && row < y + h)).count();
                    assert!(n <= 1, "axis {axis}: cell {col},{row} is in {n} zones");
                }
            }
        }
    }

    #[test]
    fn frames_stay_inside_and_tile_exactly() {
        for axis in 0..2u32 {
            for &(x, y, w, h) in &SIZES {
                let v = if axis == 1 { LRect { x, y, w: h, h: w } } else { LRect { x, y, w, h } };
                let ix = |n: &str| idx(axis, n);
                for i in 0..latch_count(axis) {
                    if table(axis)[i as usize].kind != GRID { continue; }
                    let f = latch_frame(axis, i, v);
                    assert!(f.w > 0. && f.h > 0., "empty frame");
                    assert!(f.x >= v.x && f.y >= v.y && f.x + f.w <= v.x + v.w && f.y + f.h <= v.y + v.h, "{i} escapes {v:?}: {f:?}");
                }
                let end = |a: &str, b: &str| { let (p, q) = (latch_frame(axis, ix(a), v), latch_frame(axis, ix(b), v)); if axis == 1 { (q.y - (p.y + p.h), q.y + q.h - (v.y + v.h)) } else { (q.x - (p.x + p.w), q.x + q.w - (v.x + v.w)) } };
                let (a, b) = if axis == 1 { ("Top", "Bottom") } else { ("Left", "Right") };
                assert_eq!(end(a, b), (0., 0.), "halves {v:?}");
                let (a, b, c) = if axis == 1 { ("Top Third", "Center Third", "Bottom Third") } else { ("Left Third", "Center Third", "Right Third") };
                assert_eq!(end(a, b).0, 0., "thirds {v:?}");
                let first = latch_frame(axis, ix(a), v);
                assert_eq!(if axis == 1 { first.y } else { first.x }, if axis == 1 { v.y } else { v.x }, "first third starts at the edge {v:?}");
                assert_eq!(end(b, c), (0., 0.), "thirds {v:?}");
            }
        }
    }

    #[test]
    fn portrait_hit_tests() {
        let s = LRect { x: 0., y: 0., w: 900., h: 1440. };
        assert_eq!(latch_axis(s), 1);
        assert_eq!(latch_hit_test(1, s, 1., 1.), idx(1, "Top Left") as i32);
        assert_eq!(latch_hit_test(1, s, 899., 1439.), idx(1, "Bottom Right") as i32);
        assert_eq!(latch_hit_test(1, s, 450., 0.), idx(1, "Maximize") as i32);
        // portrait: the side edges are the thirds, and Left/Right sit on the bottom edge
        assert_eq!(latch_hit_test(1, s, 0., 720.), idx(1, "Center Third") as i32);
        assert_eq!(latch_hit_test(1, s, 200., 1439.), idx(1, "Left") as i32);
        assert_eq!(latch_hit_test(1, s, 700., 1439.), idx(1, "Right") as i32);
        assert_eq!(latch_hit_test(1, s, 450., 720.), -1);
    }

    #[test]
    fn degenerate_input_is_harmless() {
        let z = LRect { x: 0., y: 0., w: 0., h: 0. };
        assert_eq!(latch_hit_test(0, z, 0., 0.), -1);
        let r = LRect { x: 5., y: 6., w: 100., h: 100. };
        assert_eq!(latch_map(r, z, SCREEN), r);
        let nowhere = latch_frame(0, 999, VIS);
        assert_eq!((nowhere.w, nowhere.h), (0., 0.));
        assert!(!unsafe { latch_target_cells(0, 999, [0u32; 4].as_mut_ptr()) });
        // window larger than the screen: kept at the origin, not pushed to a negative position
        let big = latch_fit(LRect { x: 0., y: 25., w: 720., h: 875. }, 2000., 1000., VIS);
        assert_eq!((big.x, big.y), (0., 25.));
        // a display left of and above the primary (negative coordinates)
        let to = LRect { x: -1920., y: -180., w: 1920., h: 1080. };
        let m = latch_map(LRect { x: 0., y: 0., w: 1440., h: 900. }, SCREEN, to);
        assert_eq!((m.x, m.y, m.w, m.h), (-1920., -180., 1920., 1080.));
    }

    #[test]
    fn tables_are_sane() {
        for axis in 0..2u32 {
            let n = names(axis);
            let mut seen = std::collections::HashSet::new();
            for (i, c) in table(axis).iter().enumerate() {
                match c.kind {
                    DIVIDER => assert_eq!((c.key, c.mods), (0, 0), "divider with a shortcut"),
                    GRID => {
                        assert!(!c.act.is_empty(), "{} has no drag zone", n[i]);
                        assert_eq!(c.mods, CO, "{} has no ⌃⌥ shortcut", n[i]);
                        assert!(seen.insert(n[i].clone()), "duplicate name {}", n[i]);
                    }
                    _ => assert_eq!(c.mods & CO, CO, "{} has no ⌃⌥ shortcut", n[i]),
                }
            }
            let mut keys = std::collections::HashSet::new();
            for c in table(axis).iter().filter(|c| c.mods != 0) { assert!(keys.insert((c.key, c.mods)), "shortcut used twice"); }
        }
    }

    /// "[0, 3, 1, 6]" style groups out of a JS fragment.
    fn numbers(frag: &str) -> Vec<[u32; 4]> {
        let flat: Vec<u32> = frag.split(|c: char| !c.is_ascii_digit()).filter(|x| !x.is_empty()).map(|x| x.parse().unwrap()).collect();
        flat.chunks(4).map(|c| [c[0], c[1], c[2], c[3]]).collect()
    }

    /// The website demo keeps its own copy of the landscape table (docs/main.js). It must not drift from this one.
    #[test]
    fn website_demo_matches_the_core() {
        let js = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/../docs/main.js")).expect("docs/main.js");
        let mut seen = 0;
        for line in js.lines().filter(|l| l.contains("name: \"") && l.contains(" t: [")) {
            let name = line.split("name: \"").nth(1).unwrap().split('"').next().unwrap();
            let t = numbers(line.split(" t: ").nth(1).unwrap().split(']').next().unwrap());
            let z = numbers(line.split(" z: ").nth(1).unwrap().trim_end_matches(|c| c == ' ' || c == ',' || c == '}'));
            let c = &H[idx(0, name) as usize];
            // the shortcut shown on the website is the core's key
            let label = line.split("label: \"").nth(1).unwrap().split('"').next().unwrap();
            let want = match c.key { 123 => "←", 124 => "→", 125 => "↓", 126 => "↑", 36 => "↩", 32 => "U", 34 => "I", 38 => "J",
                                     40 => "K", 2 => "D", 3 => "F", 5 => "G", 14 => "E", 15 => "R", 17 => "T", _ => "?" };
            assert_eq!(label, want, "{name}: shortcut differs from the website");
            assert_eq!(t, vec![c.target], "{name}: target differs from the website");
            assert_eq!(z, c.act.to_vec(), "{name}: drag zones differ from the website");
            seen += 1;
        }
        let grid = H.iter().filter(|c| c.kind == GRID).count();
        assert_eq!(seen, grid, "the website demo lists {seen} layouts, the core has {grid}");
    }
}
