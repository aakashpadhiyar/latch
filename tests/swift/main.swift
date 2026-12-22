import AppKit
import Carbon

// Checks for app/Helpers.swift. Run with `./build.sh test`. Exits non-zero on the first failure.
var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}

// Geo: AX uses a top-left origin, AppKit a bottom-left one. Round trips must be exact, also for screens above or left of the primary.
let h: CGFloat = 1080
for r in [NSRect(x: 0, y: 0, width: 1920, height: 1080),     // primary
          NSRect(x: 0, y: 1080, width: 1440, height: 900),   // above the primary
          NSRect(x: -1920, y: -200, width: 1920, height: 1080), // left, lower
          NSRect(x: 100, y: 50, width: 640, height: 480)] {
    check(Geo.ns(Geo.ax(r, primary: h), primary: h) == r, "round trip \(r)")
}
check(Geo.ax(NSRect(x: 0, y: 1080, width: 1440, height: 900), primary: h).y == -900, "a screen above the primary has a negative AX y")
check(Geo.axPoint(NSPoint(x: 10, y: 1070), primary: h) == CGPoint(x: 10, y: 10), "mouse near the top is near AX y 0")

// Commands: unique, non-empty shortcut text on both axes; modifiers match the Carbon masks.
for axis: UInt32 in 0...1 {
    var seen = Set<String>()
    for i in 0..<latch_count(axis) {
        let c = latch_command(axis, i)
        if Int(c.kind) == LATCH_DIVIDER { continue }
        let t = shortcutText(c)
        let key = t.drop { "⌃⌥⌘".contains($0) }
        check(t.hasPrefix("⌃⌥") && key.count == 1, "shortcut text for \(commandName(c)) is '\(t)'")
        check(seen.insert(t).inserted, "duplicate shortcut text \(t)")
        check(!commandName(c).isEmpty, "empty name")
    }
}
check(modifierFlags(UInt32(controlKey | optionKey)) == [.control, .option], "⌃⌥")
check(modifierFlags(UInt32(controlKey | optionKey | cmdKey)) == [.control, .option, .command], "⌃⌥⌘")
check(modifierFlags(0).isEmpty, "no modifiers")

// Key labels follow the keyboard. On a US/ABC layout they must be the familiar letters.
let layout = (TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()).flatMap {
    TISGetInputSourceProperty($0, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
} ?? ""
print("keyboard layout: \(layout)")
if layout.hasSuffix(".US") || layout.hasSuffix(".ABC") {
    for (code, want) in [(32, "u"), (34, "i"), (38, "j"), (40, "k"), (2, "d"), (3, "f"), (5, "g"), (14, "e"), (15, "r"), (17, "t"), (8, "c")] as [(UInt32, String)] {
        check(keyLabel(code) == want, "key \(code) is '\(keyLabel(code))', want '\(want)'")
    }
} else {
    print("not a US layout: skipping the letter check")
}
check(keyEquivalent(123) == String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!)), "left arrow")
check(keyEquivalent(36) == "\r" && keyEquivalent(51) == "\u{8}", "return and delete")

// Where the app runs from.
let home = "/Users/x"
check(RunLocation.isTemporary(path: "/Volumes/Latch/Latch.app", onReadOnlyVolume: true, home: home), "mounted disk image")
check(!RunLocation.isTemporary(path: "/Volumes/Work SSD/Apps/Latch.app", onReadOnlyVolume: false, home: home), "an app on a writable external drive is fine")
check(RunLocation.isTemporary(path: "/private/var/folders/ab/T/AppTranslocation/ABC/d/Latch.app", onReadOnlyVolume: false, home: home), "translocated")
check(RunLocation.isTemporary(path: "/Users/x/Downloads/Latch.app", onReadOnlyVolume: false, home: home), "Downloads")
check(!RunLocation.isTemporary(path: "/Applications/Latch.app", onReadOnlyVolume: false, home: home), "Applications")
check(!RunLocation.isTemporary(path: "/Users/x/Applications/Latch.app", onReadOnlyVolume: false, home: home), "~/Applications")

// Built-in tiling step.
check(!BuiltInTiling.competesWithLatch(osMajor: 14, setting: nil), "macOS 14 has no edge tiling")
check(BuiltInTiling.competesWithLatch(osMajor: 15, setting: nil), "macOS 15 default is on")
check(BuiltInTiling.competesWithLatch(osMajor: 15, setting: true), "on")
check(!BuiltInTiling.competesWithLatch(osMajor: 15, setting: false), "turned off by the user")

// latch:// links.
func cmd(_ s: String) -> String? { URL(string: s).flatMap(LatchURL.command(for:)).map { commandName(latch_command(0, $0)) } }
check(cmd("latch://snap/left") == "Left", "left")
check(cmd("latch://snap/top-left") == "Top Left", "top-left")
check(cmd("latch://snap/center-two-thirds") == "Center Two Thirds", "center-two-thirds")
check(cmd("latch://snap/next-display") == "Next Display", "next-display")
check(cmd("latch://snap/restore") == "Restore" && cmd("latch://snap/maximize") == "Maximize", "restore, maximize")
check(cmd("latch://snap/nothing") == nil, "unknown name")
check(cmd("latch://snap/") == nil && cmd("latch://snap") == nil, "empty name")
check(cmd("latch://quit/left") == nil, "other hosts are refused")
check(cmd("https://snap/left") == nil, "other schemes are refused")
check(LatchURL.slug("Center Two Thirds") == "center-two-thirds", "slug")

print(failures == 0 ? "swift checks passed" : "\(failures) swift check(s) failed")
exit(failures == 0 ? 0 : 1)
