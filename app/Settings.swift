import AppKit
import ServiceManagement
import SwiftUI

/// Mini screen drawing: target area filled, drag activation cells outlined.
enum Thumbnail {
    static func cells(_ axis: UInt32, _ i: UInt32) -> (target: [UInt32]?, act: [[UInt32]]) {
        var t = [UInt32](repeating: 0, count: 4)
        let target = latch_target_cells(axis, i, &t) ? t : nil
        var act: [[UInt32]] = [], j: UInt32 = 0, a = [UInt32](repeating: 0, count: 4)
        while latch_act_cells(axis, i, j, &a) { act.append(a); j += 1 }
        return (target, act)
    }

    static func size(_ axis: UInt32) -> CGSize { axis == 1 ? CGSize(width: 12, height: 18) : CGSize(width: 22, height: 14) }

    /// Template image for menu items (tints with the menu).
    static func image(axis: UInt32, index: UInt32) -> NSImage? {
        guard let t = cells(axis, index).target else { return nil }
        let s = size(axis), (cols, rows) = axis == 1 ? (12.0, 24.0) : (24.0, 12.0)
        let img = NSImage(size: s, flipped: true) { r in
            let frame = r.insetBy(dx: 0.75, dy: 0.75)
            NSColor.black.setStroke()
            let outline = NSBezierPath(roundedRect: frame, xRadius: 2, yRadius: 2)
            outline.lineWidth = 1.2
            outline.stroke()
            let fill = NSRect(x: frame.minX + frame.width * Double(t[0]) / cols,
                              y: frame.minY + frame.height * Double(t[1]) / rows,
                              width: frame.width * Double(t[2]) / cols,
                              height: frame.height * Double(t[3]) / rows).insetBy(dx: 1.5, dy: 1.5)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: fill, xRadius: 1, yRadius: 1).fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}

struct GridPreview: View {
    let axis: UInt32, index: UInt32

    var body: some View {
        let (target, act) = Thumbnail.cells(axis, index)
        let (cols, rows) = axis == 1 ? (12.0, 24.0) : (24.0, 12.0)
        Canvas { ctx, size in
            func rect(_ c: [UInt32]) -> CGRect {
                CGRect(x: size.width * Double(c[0]) / cols, y: size.height * Double(c[1]) / rows,
                       width: size.width * Double(c[2]) / cols, height: size.height * Double(c[3]) / rows)
            }
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4), with: .color(.secondary.opacity(0.15)))
            if let target { ctx.fill(Path(roundedRect: rect(target).insetBy(dx: 1.5, dy: 1.5), cornerRadius: 3), with: .color(.accentColor)) }
            for a in act { ctx.fill(Path(rect(a)), with: .color(.orange.opacity(0.9))) }
        }
        .frame(width: axis == 1 ? 32 : 56, height: axis == 1 ? 48 : 32)
    }
}

struct CommandsView: View {
    let axis: UInt32

    var body: some View {
        List {
            ForEach(Array(0..<latch_count(axis)), id: \.self) { i in
                let c = latch_command(axis, i)
                if Int(c.kind) == LATCH_DIVIDER {
                    Divider()
                } else {
                    HStack(spacing: 12) {
                        if Int(c.kind) == LATCH_GRID {
                            GridPreview(axis: axis, index: i)
                        } else {
                            Image(systemName: symbol(Int(c.kind))).frame(width: axis == 1 ? 32 : 56)
                        }
                        Text(commandName(c))
                        Spacer()
                        if HotKeys.unavailable.contains(i) {
                            Text("Not registered").font(.callout).foregroundStyle(.orange)
                        } else {
                            Text(shortcutText(c)).font(.system(.body, design: .rounded)).foregroundStyle(.secondary)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func symbol(_ kind: Int) -> String {
        switch kind {
        case LATCH_NEXT_DISPLAY: "arrow.right.to.line.compact"
        case LATCH_PREV_DISPLAY: "arrow.left.to.line.compact"
        case LATCH_CENTER: "align.horizontal.center"
        default: "arrow.uturn.backward"
        }
    }
}

struct SettingsView: View {
    @AppStorage("dragSnapping") private var drag = true
    // No @State: Command Line Tools ship without the SwiftUI macro plugin.
    @AppStorage("launchAtLogin") private var login = false
    @AppStorage("urlScheme") private var urlScheme = false

    var body: some View {
        TabView {
            Form {
                Toggle("Open at Login", isOn: Binding(get: { login }, set: { v in
                    if v, RunLocation.current { NSSound.beep(); return }
                    do { try v ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); login = v }
                    catch { NSSound.beep() }
                }))
                Toggle("Snap windows by dragging them to screen edges", isOn: $drag)
                LabeledContent("Accessibility") {
                    if AXIsProcessTrusted() {
                        Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Open Privacy & Security") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
                Toggle("Allow latch:// links (for scripts)", isOn: $urlScheme)
                Text("With this on, `open \"latch://snap/left\"` snaps the focused window. Layout names are lowercase with dashes: top-left, center-third, maximize, next-display, restore. Off by default, because any web page can open such a link.")
                    .font(.footnote).foregroundStyle(.secondary)
                if !HotKeys.unavailable.isEmpty {
                    let names = HotKeys.unavailable.sorted().map { commandName(latch_command(0, $0)) }.joined(separator: ", ")
                    Label("macOS refused the shortcuts for: \(names). The menu and the drag zones still work. If a shortcut does nothing, another app may be using it. Quit that app, or turn off its shortcut.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.orange)
                }
                Text("In the layout lists, orange areas mark where to drop a window for each layout.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            .onAppear { login = SMAppService.mainApp.status == .enabled }
            .tabItem { Label("General", systemImage: "gearshape") }

            CommandsView(axis: 0).tabItem { Label("Horizontal", systemImage: "rectangle") }
            CommandsView(axis: 1).tabItem { Label("Vertical", systemImage: "rectangle.portrait") }
            AboutView().tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 500, height: 520)
    }
}

enum Developer {
    static let name = "Aakash Padhiyar"
    static let website = URL(string: "https://aakashpadhiyar.github.io/")!
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Latch").font(.title.bold())
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")")
                .foregroundStyle(.secondary)
            Text("Window management for macOS.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Divider().padding(.vertical, 6)
            Text("Developed by").font(.caption).foregroundStyle(.secondary)
            Text(Developer.name).font(.headline)
            Link("aakashpadhiyar.github.io", destination: Developer.website)
            Spacer()
            Text("© 2026 \(Developer.name)").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
    }
}
