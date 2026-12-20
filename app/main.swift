import AppKit
import Carbon
import SwiftUI

extension LRect: @retroactive Equatable {
    public static func == (a: LRect, b: LRect) -> Bool { (a.x, a.y, a.w, a.h) == (b.x, b.y, b.w, b.h) }
}

func commandName(_ c: LCommand) -> String { String(cString: c.name) }

/// Carbon key code → menu key equivalent (display only; Carbon hotkeys do the real work).
func keyEquivalent(_ key: UInt32) -> String {
    let fn: [UInt32: Int] = [123: NSLeftArrowFunctionKey, 124: NSRightArrowFunctionKey,
                             125: NSDownArrowFunctionKey, 126: NSUpArrowFunctionKey]
    if let f = fn[key] { return String(Character(UnicodeScalar(f)!)) }
    let map: [UInt32: String] = [32: "u", 34: "i", 38: "j", 40: "k", 2: "d", 3: "f", 5: "g",
                                 14: "e", 15: "r", 17: "t", 8: "c", 36: "\r", 51: "\u{8}"]
    return map[key] ?? ""
}

func modifierFlags(_ m: UInt32) -> NSEvent.ModifierFlags {
    var f: NSEvent.ModifierFlags = []
    if m & UInt32(controlKey) != 0 { f.insert(.control) }
    if m & UInt32(optionKey) != 0 { f.insert(.option) }
    if m & UInt32(cmdKey) != 0 { f.insert(.command) }
    return f
}

enum HotKeys {
    static func register() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            Snapper.shared.perform(id.id)
            return noErr
        }, 1, &spec, nil, nil)
        for i in 0..<latch_count(0) {
            let c = latch_command(0, i)
            guard c.mods != 0 else { continue }
            var ref: EventHotKeyRef?
            RegisterEventHotKey(c.key, c.mods, EventHotKeyID(signature: OSType(0x4C54_4348), id: i),
                                GetApplicationEventTarget(), 0, &ref)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let drag = DragSnap()
    private var settings: NSWindow?
    private var onboarding: NSWindow?

    func applicationDidFinishLaunching(_: Notification) {
        LoginItem.enableByDefaultOnce()
        let icon = Bundle.main.url(forResource: "menubar", withExtension: "svg").flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "Latch")
        icon?.size = NSSize(width: 22, height: 16)
        icon?.isTemplate = true
        item.button?.image = icon
        item.menu = NSMenu()
        item.menu?.delegate = self
        Win.trackActiveApp()
        HotKeys.register()
        drag.start()
        // Without Accessibility, macOS silently ignores every move/resize: show it, and notice when it's granted.
        refreshTrust()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshTrust() }
        // Every launch without permission: system prompt (adds Latch to the list) + our step-by-step guide.
        if !AXIsProcessTrusted() {
            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
            openAccessibility()
        }
    }

    private func refreshTrust() {
        let ok = AXIsProcessTrusted()
        if ok != (item.button?.appearsDisabled == false) { log.notice("accessibility trusted=\(ok)") }
        item.button?.appearsDisabled = !ok
        item.button?.toolTip = ok ? "Latch" : "Latch: Accessibility access required"
    }

    @objc private func openAccessibility() {
        if onboarding == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: OnboardingView { [weak self] in
                self?.onboarding?.close()
            }))
            w.title = "Latch Setup"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            onboarding = w
        }
        onboarding?.center()
        onboarding?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // Rebuilt on open so names follow the axis (landscape/portrait) of the focused window's screen.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            let warn = menu.addItem(withTitle: "Grant Accessibility Access…", action: #selector(openAccessibility), keyEquivalent: "")
            warn.target = self
            menu.addItem(.separator())
        }
        let screen = Win.focused()?.frame.map(Geo.screen(containing:)) ?? NSScreen.main
        let axis = screen.map { latch_axis(Geo.ax($0.frame)) } ?? 0
        for i in 0..<latch_count(axis) {
            let c = latch_command(axis, i)
            if Int(c.kind) == LATCH_DIVIDER { menu.addItem(.separator()); continue }
            let mi = NSMenuItem(title: commandName(c), action: #selector(run(_:)), keyEquivalent: keyEquivalent(c.key))
            mi.keyEquivalentModifierMask = modifierFlags(c.mods)
            mi.tag = Int(i)
            mi.target = self
            mi.image = Thumbnail.image(axis: axis, index: i)
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "About Latch", action: #selector(openAbout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Accessibility Setup…", action: #selector(openAccessibility), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit Latch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func openAbout() {
        let credits = NSMutableAttributedString(string: "Developed by \(Developer.name)\n", attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
        credits.append(NSAttributedString(string: "aakashpadhiyar.github.io", attributes: [
            .font: NSFont.systemFont(ofSize: 11), .link: Developer.website]))
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        credits.addAttribute(.paragraphStyle, value: center, range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func run(_ sender: NSMenuItem) { Snapper.shared.perform(UInt32(sender.tag)) }

    @objc private func openSettings() {
        if settings == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Latch Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            settings = w
        }
        settings?.center()
        settings?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
