import AppKit
import Carbon
import SwiftUI

enum HotKeys {
    /// Command slots macOS refused to register. It only reports a clash inside this process; another app holding the
    /// same shortcut is not reported (checked on macOS 27). Both layout tables share slots, so one set covers both.
    static private(set) var unavailable = Set<UInt32>()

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
            let status = RegisterEventHotKey(c.key, c.mods, EventHotKeyID(signature: OSType(0x4C54_4348), id: i),
                                             GetApplicationEventTarget(), 0, &ref)
            if status != noErr {
                unavailable.insert(i)
                log.error("shortcut for \(commandName(c), privacy: .public) was refused (status \(status))")
            }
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
        // First launch without permission: system prompt (adds Latch to the list) + our step-by-step guide.
        // After that only the dimmed icon and the menu item remain, so "Not Now" isn't asked again at every login.
        // Not from a disk image or Downloads: the user is about to move the app, and the real copy must still get the setup.
        if !AXIsProcessTrusted(), !RunLocation.current, !UserDefaults.standard.bool(forKey: "setupShown") {
            UserDefaults.standard.set(true, forKey: "setupShown")
            AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
            openAccessibility()
        }
        if RunLocation.current {
            log.notice("running from a temporary location: \(Bundle.main.bundlePath, privacy: .public)")
            DispatchQueue.main.async { self.warnTemporaryLocation() }
        }
    }

    private func warnTemporaryLocation() {
        let a = NSAlert()
        a.messageText = "Move Latch to Applications"
        a.informativeText = "Latch is running from a disk image or the Downloads folder. Drag it into the Applications folder and open it from there, so it can open at login and keep its Accessibility access."
        a.addButton(withTitle: "OK")
        a.addButton(withTitle: "Quit Latch")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertSecondButtonReturn { NSApp.terminate(nil) }
    }

    /// latch://snap/left. Off unless the user turns it on in Settings: any web page can open such a link.
    func application(_: NSApplication, open urls: [URL]) {
        for url in urls {
            guard UserDefaults.standard.bool(forKey: "urlScheme") else {
                log.notice("ignored a latch:// link: the setting is off")
                Toast.shared.show("Latch ignored a latch:// link. Turn on “Allow latch:// links” in Settings to use them.", once: "url-off")
                continue
            }
            guard let i = LatchURL.command(for: url) else { log.notice("unknown latch:// link: \(url.absoluteString, privacy: .public)"); NSSound.beep(); continue }
            Snapper.shared.perform(i)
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
            let taken = HotKeys.unavailable.contains(i)
            let mi = NSMenuItem(title: commandName(c), action: #selector(run(_:)), keyEquivalent: taken ? "" : keyEquivalent(c.key))
            mi.keyEquivalentModifierMask = taken ? [] : modifierFlags(c.mods)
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
