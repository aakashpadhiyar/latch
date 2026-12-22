<p align="center"><img src="docs/assets/icon-128.png" width="96" alt="Latch icon"></p>

<h1 align="center">Latch</h1>

<p align="center">Window management for macOS. Snap windows to halves, thirds and corners with a shortcut or a drag to the screen edge.</p>

<p align="center">
  <a href="https://github.com/aakashpadhiyar/latch/releases/latest/download/Latch.dmg"><b>Download</b></a> ·
  <a href="https://aakashpadhiyar.github.io/latch/">Website</a> ·
  <a href="https://github.com/aakashpadhiyar/latch/releases">Releases</a>
</p>

## Requirements

A Mac with Apple silicon (M1 or later) running macOS 13 Ventura or later.

## Install

1. Download `Latch.dmg` from the [latest release](https://github.com/aakashpadhiyar/latch/releases/latest) and drag Latch into Applications.
2. Latch isn't notarized yet. On first launch, Control-click Latch and choose **Open**, or use **Open Anyway** in System Settings › Privacy & Security.
3. Follow the setup window to grant Accessibility access, which Latch needs to move other apps' windows.
4. On macOS 15 and later, turn off **Drag windows to screen edges to tile** in System Settings › Desktop & Dock so it doesn't compete with Latch. The setup window shows this step only when it applies.

## Shortcuts

| Layout | Shortcut |
|---|---|
| Left / Right half | `⌃⌥←` `⌃⌥→` |
| Top / Bottom half | `⌃⌥↑` `⌃⌥↓` |
| Quarters | `⌃⌥U` `⌃⌥I` `⌃⌥J` `⌃⌥K` |
| Thirds | `⌃⌥D` `⌃⌥F` `⌃⌥G` |
| Two thirds | `⌃⌥E` `⌃⌥R` `⌃⌥T` |
| Maximize | `⌃⌥↩` |
| Center | `⌃⌥C` |
| Restore | `⌃⌥⌫` |
| Next / Previous display | `⌃⌥⌘→` `⌃⌥⌘←` |

Dragging a window to a screen edge or corner shows a preview of where it will go. Release to snap.

If a shortcut does nothing, another window manager (Rectangle, Magnet, …) may be using it. Quit that app or turn off its shortcut; macOS doesn't tell Latch when another app holds a shortcut. The menu and the drag zones work either way. A window in native full screen can't be moved, and Latch says so.

### Links for scripts

Settings › General has **Allow latch:// links**, off by default. With it on, `open "latch://snap/left"` snaps the focused window. Names are the layout names in lowercase with dashes: `top-left`, `center-third`, `maximize`, `next-display`, `restore`.

## Privacy

Latch reads and sets window positions and sizes. It does not read keystrokes (it registers its own shortcuts with macOS), does not access photos, files or browsing data, and makes no network connections. The build fails if the app links a networking framework or imports a socket function, so this is checked, not just stated.

`latch://` links are ignored unless you turn them on, because any web page can open such a link.

## Building

Requires Xcode Command Line Tools and Rust.

```sh
./build.sh            # build/Latch.app (runs the Rust tests first)
./build.sh install    # build and copy to ~/Applications
./build.sh test       # run every check without building the app
./build.sh e2e        # move a throwaway test window with Latch's own code (needs Accessibility for the terminal)
./dmg.sh              # build/Latch-<version>.dmg
```

The checks: the Rust unit tests (layout geometry, drag zones, and that the website demo's layout table matches the core), the C bridge check, and a Swift test program for coordinates, shortcut text and `latch://` links. [TESTING.md](TESTING.md) lists what is still tested by hand before a release.

- `core/`: layout engine in Rust (grid math, drag zones, display mapping), exposed to Swift through a C header.
- `tests/swift/`: tests for the Swift helpers in `app/Helpers.swift`.
- `app/`: the macOS app in Swift and SwiftUI (menu bar, shortcuts, Accessibility, drag snapping, settings).
- `assets/`: icon and menu bar artwork as SVG. Icons are generated at build time.
- `docs/`: the website, served by GitHub Pages.

## How it works

Rust owns the layout tables and all the geometry. Swift owns everything that touches macOS: the menu bar, shortcuts, the Accessibility calls that move windows, and the windows you see. The two meet at one C header, `core/latch.h`, with ten functions. Only numbers, rectangles and fixed layout names cross it, and Rust never calls a macOS API. That keeps the core testable on its own and the boundary easy to review. `core/bridge.txt` lists the allowed functions, and `./build.sh` fails if the header or the Rust exports differ from it, so adding one is a deliberate edit in three places.

## Developer

Designed and built by [Aakash Padhiyar](https://aakashpadhiyar.github.io/).

## License

[MIT](LICENSE). Free to use, modify and distribute.
