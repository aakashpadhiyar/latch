import AppKit

/// A short message near the top of the screen. Needs no notification permission.
final class Toast {
    static let shared = Toast()
    private var lastShown: [String: Date] = [:]
    private var hide: DispatchWorkItem?
    private let label = NSTextField(wrappingLabelWithString: "")
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = 10
        v.layer?.masksToBounds = true
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.preferredMaxLayoutWidth = 380
        label.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -16),
            label.topAnchor.constraint(equalTo: v.topAnchor, constant: 11),
            label.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -11),
        ])
        p.contentView = v
        return p
    }()

    /// `once` names a message that is shown at most once a minute, so repeated key presses don't stack it up.
    func show(_ text: String, once key: String? = nil) {
        if let key {
            if let t = lastShown[key], Date().timeIntervalSince(t) < 60 { return }
            lastShown[key] = Date()
        }
        label.stringValue = text
        guard let content = panel.contentView else { return }
        let size = content.fittingSize
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        let vis = screen?.visibleFrame ?? .zero
        panel.setFrame(NSRect(x: vis.midX - size.width / 2, y: vis.maxY - size.height - 24, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hide?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }
}
