import AppKit
import ApplicationServices
import os

let log = Logger(subsystem: "io.github.aakashpadhiyar.latch", category: "snap")

struct Win {
    let el: AXUIElement

    /// Last app other than Latch that became active (Latch's own menu can make *it* "frontmost").
    static var lastApp: pid_t?
    static func trackActiveApp() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let pid = app?.processIdentifier, pid != getpid() { lastApp = pid }
        }
        lastApp = NSWorkspace.shared.frontmostApplication.map(\.processIdentifier).flatMap { $0 == getpid() ? nil : $0 }
    }

    /// Set when the last `focused()` found an app that refused Accessibility access (limited "Choose Apps" mode).
    static var blockedApp: String?

    static func focused() -> Win? {
        blockedApp = nil
        var candidates: [pid_t] = []
        var app: CFTypeRef?
        if AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString, &app) == .success,
           let app, CFGetTypeID(app) == AXUIElementGetTypeID() {
            var pid: pid_t = 0
            if AXUIElementGetPid(app as! AXUIElement, &pid) == .success { candidates.append(pid) }
        }
        if let p = NSWorkspace.shared.frontmostApplication?.processIdentifier { candidates.append(p) }
        if let p = lastApp { candidates.append(p) }
        for pid in candidates where pid != getpid() {
            let el = AXUIElementCreateApplication(pid)
            var err = AXError.success
            if let w = attr(el, kAXFocusedWindowAttribute, &err) ?? attr(el, kAXMainWindowAttribute) { return Win(el: w) }
            if err == .apiDisabled || err == .cannotComplete, blockedApp == nil {
                blockedApp = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "this app"
            }
        }
        return nil
    }

    /// Window under a top-left-origin point.
    static func at(_ p: CGPoint) -> Win? {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.2)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(sys, Float(p.x), Float(p.y), &hit) == .success, var cur = hit else { return nil }
        for _ in 0..<32 {
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(cur, kAXRoleAttribute as CFString, &role)
            if role as? String == kAXWindowRole { return Win(el: cur) }
            if let w = attr(cur, kAXWindowAttribute) { return Win(el: w) }
            guard let parent = attr(cur, kAXParentAttribute) else { return nil }
            cur = parent
        }
        return nil
    }

    private static func attr(_ el: AXUIElement, _ name: String, _ error: UnsafeMutablePointer<AXError>? = nil) -> AXUIElement? {
        var v: CFTypeRef?
        let r = AXUIElementCopyAttributeValue(el, name as CFString, &v)
        error?.pointee = r
        guard r == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    /// Native full screen (its own Space). Windows in it can't be moved.
    var isFullScreen: Bool {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, "AXFullScreen" as CFString, &v) == .success && (v as? Bool) == true
    }

    var id: Int { Int(CFHash(el)) }

    var frame: LRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &s) == .success else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pt)
        AXValueGetValue(s as! AXValue, .cgSize, &sz)
        return LRect(x: pt.x, y: pt.y, w: sz.width, h: sz.height)
    }

    func set(_ r: LRect) {
        // Apps with AXEnhancedUserInterface on (Chrome/Electron when assistive tools run) animate and drop moves.
        var pid: pid_t = 0
        AXUIElementGetPid(el, &pid)
        let app = AXUIElementCreateApplication(pid), eui = "AXEnhancedUserInterface" as CFString
        var flag: CFTypeRef?
        let enhanced = AXUIElementCopyAttributeValue(app, eui, &flag) == .success && (flag as? Bool) == true
        if enhanced { AXUIElementSetAttributeValue(app, eui, kCFBooleanFalse) }
        defer { if enhanced { AXUIElementSetAttributeValue(app, eui, kCFBooleanTrue) } }
        var pt = CGPoint(x: r.x, y: r.y), sz = CGSize(width: r.w, height: r.h)
        let pos = AXValueCreate(.cgPoint, &pt)!, size = AXValueCreate(.cgSize, &sz)!
        // size → position → size: lets windows cross displays and shrink without being clamped.
        AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, size)
        AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, pos)
        AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, size)
    }
}

final class Snapper {
    static let shared = Snapper()
    // ponytail: keyed by CFHash of the AX element, entries never pruned; fine for a session's worth of windows.
    private var restore: [Int: LRect] = [:]
    private var snapped: [Int: LRect] = [:]

    func perform(_ i: UInt32, on win: Win? = Win.focused()) {
        guard let win, let f = win.frame else { noWindow(i, blocked: win == nil ? Win.blockedApp : nil); return }
        if win.isFullScreen {
            log.notice("command \(i): window is in full screen")
            Toast.shared.show("Latch can’t move a full-screen window. Exit full screen first.")
            NSSound.beep()
            return
        }
        log.notice("command \(i) on window at \(f.x),\(f.y)")
        let screen = Geo.screen(containing: f)
        let vis = Geo.ax(screen.visibleFrame), axis = latch_axis(Geo.ax(screen.frame))
        switch Int(latch_command(axis, i).kind) {
        case LATCH_GRID: apply(latch_frame(axis, i, vis), to: win)
        case LATCH_CENTER: apply(latch_center(f, vis), to: win)
        case LATCH_RESTORE:
            guard let r = restore[win.id] else { NSSound.beep(); return }
            win.set(r); restore[win.id] = nil; snapped[win.id] = nil
        case LATCH_NEXT_DISPLAY, LATCH_PREV_DISPLAY:
            let screens = NSScreen.screens.sorted { $0.frame.minX < $1.frame.minX }
            guard screens.count > 1, let at = screens.firstIndex(of: screen) else { NSSound.beep(); return }
            let step = Int(latch_command(axis, i).kind) == LATCH_NEXT_DISPLAY ? 1 : -1
            let to = screens[(at + step + screens.count) % screens.count]
            apply(latch_map(f, vis, Geo.ax(to.visibleFrame)), to: win)
        default: break
        }
    }

    /// Say why nothing moved, instead of only beeping.
    private func noWindow(_ i: UInt32, blocked: String?) {
        log.notice("command \(i): no window (trusted=\(AXIsProcessTrusted()), blocked=\(blocked ?? "none", privacy: .public))")
        if !AXIsProcessTrusted() {
            Toast.shared.show("Latch needs Accessibility access. Open Latch’s menu to set it up.", once: "no-access")
        } else if let app = blocked {
            Toast.shared.show("Latch can’t reach \(app)’s windows. If you chose limited access, add \(app) under Privacy & Security.", once: "blocked-\(app)")
        }
        NSSound.beep()
    }

    func apply(_ r: LRect, to win: Win) {
        if let cur = win.frame, restore[win.id] == nil || snapped[win.id] != cur { restore[win.id] = cur }
        win.set(r)
        // App enforces a min/max size: align flush with the target's screen edge instead of leaving it off-slot.
        if let got = win.frame, abs(got.w - r.w) > 1 || abs(got.h - r.h) > 1 {
            win.set(latch_fit(r, got.w, got.h, Geo.ax(Geo.screen(containing: r).visibleFrame)))
        }
        snapped[win.id] = win.frame
    }
}

/// Drag a window into a screen-edge activation area → preview → snap on release.
final class DragSnap {
    private var win: Win?
    private var origin: LRect?
    private var moving = false
    private var target: LRect?
    private let overlay = Overlay()

    var enabled: Bool { UserDefaults.standard.object(forKey: "dragSnapping") as? Bool ?? true }

    func start() {
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] e in
            self?.handle(e)
        }
    }

    private func handle(_ e: NSEvent) {
        let mouse = NSEvent.mouseLocation
        switch e.type {
        case .leftMouseDown:
            guard enabled else { return }
            win = Win.at(Geo.axPoint(mouse)); origin = win?.frame; moving = false
        case .leftMouseDragged:
            guard let win, let start = origin else { return }
            if !moving {
                // Moved but same size = a title-bar drag, not a resize.
                guard let f = win.frame, (f.x, f.y) != (start.x, start.y), (f.w, f.h) == (start.w, start.h) else { return }
                moving = true
                log.notice("drag started")
            }
            guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else { return }
            let full = Geo.ax(screen.frame), axis = latch_axis(full), p = Geo.axPoint(mouse)
            let i = latch_hit_test(axis, full, p.x, p.y)
            if i < 0 { target = nil; overlay.hide(); return }
            let r = latch_frame(axis, UInt32(i), Geo.ax(screen.visibleFrame))
            target = r
            overlay.show(Geo.ns(r))
        case .leftMouseUp:
            if moving, let win, let target { log.notice("drag snap"); Snapper.shared.apply(target, to: win) }
            overlay.hide(); win = nil; origin = nil; target = nil; moving = false
        default: break
        }
    }
}

final class Overlay {
    private let panel: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = 12
        v.layer?.masksToBounds = true
        v.layer?.borderWidth = 1
        v.layer?.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        p.contentView = v
        return p
    }()

    func show(_ r: NSRect) {
        let r = r.insetBy(dx: 6, dy: 6)
        if panel.isVisible {
            guard panel.frame != r else { return }
            NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().setFrame(r, display: true) }
        } else {
            panel.setFrame(r, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panel.animator().alphaValue = 1
        }
    }

    func hide() { panel.orderOut(nil) }
}
