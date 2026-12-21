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
4. Optional: in System Settings › Desktop & Dock, turn off **Drag windows to screen edges to tile** so it doesn't compete with Latch.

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

## Privacy

Latch reads and sets window positions and sizes. It does not read keystrokes (it registers its own shortcuts with macOS), does not access photos, files or browsing data, and makes no network connections.

## Building

Requires Xcode Command Line Tools and Rust.

```sh
./build.sh            # build/Latch.app (runs the Rust tests first)
./build.sh install    # build and copy to ~/Applications
./dmg.sh              # build/Latch-<version>.dmg
```

- `core/`: layout engine in Rust (grid math, drag zones, display mapping), exposed to Swift through a C header.
- `app/`: the macOS app in Swift and SwiftUI (menu bar, shortcuts, Accessibility, drag snapping, settings).
- `assets/`: icon and menu bar artwork as SVG. Icons are generated at build time.
- `docs/`: the website, served by GitHub Pages.

## Developer

Designed and built by [Aakash Padhiyar](https://aakashpadhiyar.github.io/).

## License

[MIT](LICENSE). Free to use, modify and distribute.
