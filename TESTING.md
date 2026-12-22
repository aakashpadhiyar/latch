# Testing

Automatic: `./build.sh test`, and `./build.sh e2e`, which snaps, restores and maximizes a throwaway window and checks that a full-screen window is left alone. `e2e` needs Accessibility access for the terminal and briefly switches to a full-screen Space. It runs the Rust tests, the C bridge check and the Swift tests. A normal `./build.sh` runs them too, then checks that the app links no networking API.

Run this list by hand before each release. Use a window of your own, not one with unsaved work.

## Apps

For each app: left half, right third, maximize, center, restore, next display, and a drag to the bottom edge for thirds.

| App | Why | Expected |
|---|---|---|
| Finder, Notes, Preview, Safari | ordinary windows | exact frames |
| Chrome or another Electron app | `AXEnhancedUserInterface` | no animation glitch, lands exactly |
| Terminal | resizes in character steps | flush to the slot edge |
| System Settings | maximum width 740 | flush to the right edge on a right half |
| Calculator | fixed size | centered or flush, not off screen |
| An app with a minimum width of 925 | | flush, on screen |
| Latch's own Settings | own process | snaps; the menu still targets the previous app |
| An app in native full screen | | message on screen, window untouched |

Open Latch's menu with Safari in front and pick Left: Safari must move.

## Displays

Laptop only; external display to the right, to the left, above; a portrait display (menu shows Top/Bottom); mixed Retina and non-Retina; Dock left or hidden; menu bar auto-hidden; Stage Manager; two Spaces; unplug a display during a drag.

## Keyboards

US, ABC-QWERTZ, French: shortcuts work and the menu shows the right letters.

## Permissions and install

1. Fresh account: setup window appears, prompt works, the icon lights up without a restart.
2. Cancel the prompt: the "No dialog?" notice appears. Quit and reopen: the setup window does not come back by itself.
3. Limited access ("Choose Apps") with only Safari: Safari snaps; another app shows the "can't reach" message. (Not yet confirmed on a real limited-access setup.)
4. Revoke access while running: the icon dims within 2 seconds, no crash.
5. `./build.sh install` keeps the Accessibility grant.
6. Open from the DMG, and from Downloads: the "Move Latch to Applications" alert appears and no login item is added.
7. From /Applications: Latch starts after a reboot; turn it off in Settings and it doesn't.
8. `latch://snap/left` does nothing until the Settings toggle is on, then moves the focused window.

## Release

- `./build.sh test` passes.
- `./dmg.sh` builds; `hdiutil verify` passes; the mounted app passes `codesign --verify`.
- The uploaded `Latch.dmg` checksum matches the local file, and the website download link resolves.
- Idle CPU is 0% over 60 seconds.
