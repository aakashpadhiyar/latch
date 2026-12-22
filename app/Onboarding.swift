import AppKit
import ServiceManagement
import SwiftUI

enum SystemSettings {
    static func open(_ pane: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!) }
    static func accessibility() { open("com.apple.preference.security?Privacy_Accessibility") }
    static func desktopAndDock() { open("com.apple.Desktop-Settings.extension") }
}

/// Shown on launch until Accessibility access is granted. Re-checks every second.
struct OnboardingView: View {
    var done: () -> Void
    @AppStorage("accessRequestedAt") private var requestedAt = 0.0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let granted = AXIsProcessTrusted()
            VStack(alignment: .leading, spacing: 20) {
                header
                steps(granted: granted)
                AccessSummary()
                Divider()
                footer(granted: granted)
            }
            .padding(28)
            .frame(width: 560)
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text("Allow Latch to Arrange Your Windows").font(.title2.weight(.semibold))
                Text("Latch uses Accessibility to move and resize windows in other apps. You only need to do this once.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func steps(granted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Step(n: 1, title: "Request access",
                 detail: "In the dialog that appears, click Override System Protections, then Allow System & App Protection Override, and confirm with Touch ID or your password.") {
                Button("Request Access", action: requestAccess).disabled(granted)
                if !granted, requestedAt > 0, Date().timeIntervalSince1970 - requestedAt > 3 {
                    Notice(title: "No dialog?",
                           text: "macOS may hold the dialog back for a while after it’s been cancelled. Restart your Mac and try again, or set up limited access in System Settings.")
                }
            }
            Step(n: 2, title: "Confirm in System Settings",
                 detail: "Latch should appear under Privacy & Security › System & App Protection Override.") {
                Button("Open Privacy & Security") { SystemSettings.accessibility() }
            }
            // Only where macOS has its own edge tiling and it is still on.
            if BuiltInTiling.competesWithLatch() {
                Step(n: 3, title: "Turn off built-in tiling (recommended)",
                     detail: "In Desktop & Dock, turn off “Drag windows to screen edges to tile” so it doesn’t conflict with Latch.") {
                    Button("Open Desktop & Dock") { SystemSettings.desktopAndDock() }
                }
            }
        }
    }

    private func footer(granted: Bool) -> some View {
        HStack {
            Label(granted ? "Access granted. Latch is ready." : "Waiting for access…",
                  systemImage: granted ? "checkmark.circle.fill" : "clock")
                .foregroundStyle(granted ? .green : .secondary)
            Spacer()
            Button(granted ? "Done" : "Not Now", action: done).keyboardShortcut(.defaultAction)
        }
    }

    private func requestAccess() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        // macOS shows the dialog when Latch first reads another app's windows (read only).
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app != .current {
            var v: CFTypeRef?
            AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute as CFString, &v)
        }
        requestedAt = Date().timeIntervalSince1970
    }
}

/// What the permission allows vs. what Latch actually uses.
private struct AccessSummary: View {
    private let rows: [(used: Bool, title: String, detail: String)] = [
        (true, "Windows", "Reads window positions and sets their size and location."),
        (false, "Keystrokes", "Only Latch’s own ⌃⌥ shortcuts are registered. Typing is never read."),
        (false, "Photos, files and browsing", "Never accessed."),
        (false, "Network", "Latch makes no network connections."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What Latch Uses").font(.headline)
            Text("The macOS dialog lists everything this permission level allows. Latch only uses window control.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 6) {
                ForEach(rows, id: \.title) { row in
                    GridRow {
                        Image(systemName: row.used ? "checkmark.circle.fill" : "minus.circle")
                            .foregroundStyle(row.used ? Color.green : Color.secondary)
                        Text(row.title).fontWeight(.medium)
                        Text(row.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }
            }
            Text("Prefer limited access? Choose “Choose Apps” in the dialog and add only the apps you want Latch to manage. Apps not on the list won’t respond.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct Notice: View {
    let title: String, text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout.weight(.semibold))
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct Step<Action: View>: View {
    let n: Int, title: String, detail: String
    @ViewBuilder var action: Action

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.callout.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                action
            }
        }
    }
}

enum LoginItem {
    /// Open at Login defaults to on: registered once, on first launch.
    static func enableByDefaultOnce() {
        // A disk image or Downloads copy would register a path that goes away. Wait for the real install.
        guard !RunLocation.current else { return }
        let d = UserDefaults.standard
        // Reinstalled (e.g. from the disk image): keep the user's choice pointing at this copy.
        if d.bool(forKey: "launchAtLogin"), SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
        guard !d.bool(forKey: "loginItemDefaultApplied") else { return }
        d.set(true, forKey: "loginItemDefaultApplied")
        if (try? SMAppService.mainApp.register()) != nil { d.set(true, forKey: "launchAtLogin") }
    }
}
