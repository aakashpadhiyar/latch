import AppKit
import ApplicationServices

// Drives Latch's own Snapper against a window in a separate process (tests/e2e/window).
// Needs Accessibility access for the terminal that runs it, and briefly switches to a full-screen Space.
// Run with ./build.sh e2e.
var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) { if !ok { failures += 1; print("FAIL (line \(line)): \(what)") } else { print("ok: \(what)") } }
func wait(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

let pid = pid_t(CommandLine.arguments[1])!
let appEl = AXUIElementCreateApplication(pid)
var v: CFTypeRef?
guard AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &v) == .success, let wins = v as? [AXUIElement], let first = wins.first else { print("FAIL: no window"); exit(1) }
let win = Win(el: first)
let start = win.frame!
let screen = Geo.screen(containing: start)
let vis = Geo.ax(screen.visibleFrame)
func idx(_ n: String) -> UInt32 { (0..<latch_count(0)).first { commandName(latch_command(0, $0)) == n }! }
print("window starts at \(start), visible area \(vis)")

check(!win.isFullScreen, "a normal window is not reported as full screen")

Snapper.shared.perform(idx("Left"), on: win); wait(0.6)
var f = win.frame!
check(abs(f.x - vis.x) < 2 && abs(f.w - (vis.w / 2).rounded()) < 2 && abs(f.h - vis.h) < 2, "Left half: \(f)")
Snapper.shared.perform(idx("Right Third"), on: win); wait(0.6)
f = win.frame!
check(abs(f.x - (vis.x + (vis.w * 16 / 24).rounded())) < 2 && abs(f.w - vis.w / 3) < 2, "Right third: \(f)")
Snapper.shared.perform(idx("Restore"), on: win); wait(0.6)
f = win.frame!
check(abs(f.x - start.x) < 2 && abs(f.y - start.y) < 2 && abs(f.w - start.w) < 2 && abs(f.h - start.h) < 2, "Restore returns to the start: \(f)")

// Full screen (F3): Latch must refuse and leave the window alone.
kill(pid, SIGUSR1); wait(3.5)
check(win.isFullScreen, "the window is reported as full screen")
let before = win.frame!
Snapper.shared.perform(idx("Left"), on: win); wait(0.6)
check(win.frame! == before, "a full-screen window is not moved")
kill(pid, SIGUSR1); wait(3.0)
check(!win.isFullScreen, "back out of full screen")
Snapper.shared.perform(idx("Maximize"), on: win); wait(0.6)
f = win.frame!
check(abs(f.w - vis.w) < 2 && abs(f.h - vis.h) < 2, "Maximize after leaving full screen: \(f)")
print(failures == 0 ? "end-to-end checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
