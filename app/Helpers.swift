import AppKit
import Carbon

// Pure helpers. No app state, so tests/swift can compile this file on its own.

extension LRect: @retroactive Equatable {
    public static func == (a: LRect, b: LRect) -> Bool { (a.x, a.y, a.w, a.h) == (b.x, b.y, b.w, b.h) }
}

func commandName(_ c: LCommand) -> String { String(cString: c.name) }

// NSScreen uses bottom-left origin; AX (and the Rust core) use top-left.
enum Geo {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    static func ax(_ r: NSRect, primary h: CGFloat = primaryHeight) -> LRect { LRect(x: r.minX, y: h - r.maxY, w: r.width, h: r.height) }
    static func ns(_ r: LRect, primary h: CGFloat = primaryHeight) -> NSRect { NSRect(x: r.x, y: h - r.y - r.h, width: r.w, height: r.h) }
    static func axPoint(_ p: NSPoint, primary h: CGFloat = primaryHeight) -> CGPoint { CGPoint(x: p.x, y: h - p.y) }

    static func screen(containing r: LRect) -> NSScreen {
        let c = NSPoint(x: r.x + r.w / 2, y: primaryHeight - (r.y + r.h / 2))
        return NSScreen.screens.first { NSMouseInRect(c, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
}

/// What the key at this position is called on the keyboard the user is typing on (QWERTY, AZERTY, QWERTZ…).
/// Shortcuts are registered by key position, so this is only for showing them.
func keyLabel(_ key: UInt32) -> String {
    guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
          let raw = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return "" }
    let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
    var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
    let status = data.withUnsafeBytes { buf -> OSStatus in
        guard let layout = buf.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return -1 }
        return UCKeyTranslate(layout, UInt16(key), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                              OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
    }
    return status == noErr && length > 0 ? String(utf16CodeUnits: chars, count: length).lowercased() : ""
}

/// Carbon key code → menu key equivalent (display only; Carbon hotkeys do the real work).
func keyEquivalent(_ key: UInt32) -> String {
    let fn: [UInt32: Int] = [123: NSLeftArrowFunctionKey, 124: NSRightArrowFunctionKey,
                             125: NSDownArrowFunctionKey, 126: NSUpArrowFunctionKey]
    if let f = fn[key] { return String(Character(UnicodeScalar(f)!)) }
    if key == 36 { return "\r" }
    if key == 51 { return "\u{8}" }
    return letter(key)
}

/// The key's letter on the current layout, or its US letter if the layout can't be read.
func letter(_ key: UInt32) -> String {
    let us: [UInt32: String] = [32: "u", 34: "i", 38: "j", 40: "k", 2: "d", 3: "f", 5: "g", 14: "e", 15: "r", 17: "t", 8: "c"]
    let l = keyLabel(key)
    return l.isEmpty ? us[key] ?? "" : l
}

func modifierFlags(_ m: UInt32) -> NSEvent.ModifierFlags {
    var f: NSEvent.ModifierFlags = []
    if m & UInt32(controlKey) != 0 { f.insert(.control) }
    if m & UInt32(optionKey) != 0 { f.insert(.option) }
    if m & UInt32(cmdKey) != 0 { f.insert(.command) }
    return f
}

func shortcutText(_ c: LCommand) -> String {
    let m = modifierFlags(c.mods)
    let glyphs: [UInt32: String] = [123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 51: "⌫"]
    return (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "") + (m.contains(.command) ? "⌘" : "")
        + (glyphs[c.key] ?? letter(c.key).uppercased())
}

/// Running from a disk image or a Downloads copy: the login item and the Accessibility grant would point at a path that goes away.
enum RunLocation {
    static func isTemporary(path: String, onReadOnlyVolume: Bool, home: String = NSHomeDirectory()) -> Bool {
        path.contains("/AppTranslocation/") || path.hasPrefix(home + "/Downloads/") || (path.hasPrefix("/Volumes/") && onReadOnlyVolume)
    }

    static var current: Bool {
        let path = Bundle.main.bundlePath
        let readOnly = (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) ?? false
        return isTemporary(path: path, onReadOnlyVolume: readOnly)
    }
}

enum BuiltInTiling {
    /// Edge-drag tiling arrived in macOS 15 and is on there unless the user switched it off.
    static func competesWithLatch(osMajor: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                                  setting: Bool? = (UserDefaults(suiteName: "com.apple.WindowManager")?
                                      .object(forKey: "EnableTilingByEdgeDrag") as? NSNumber)?.boolValue) -> Bool {
        osMajor >= 15 && setting != false
    }
}

/// latch://snap/left-third and so on. Names come from the landscape table, lowercased with dashes;
/// the slot is the same on portrait screens.
enum LatchURL {
    static func slug(_ name: String) -> String { name.lowercased().replacingOccurrences(of: " ", with: "-") }

    static func command(for url: URL) -> UInt32? {
        guard url.scheme == "latch", url.host == "snap" else { return nil }
        let want = url.path.split(separator: "/").first.map(String.init) ?? ""
        return (0..<latch_count(0)).first { i in
            let c = latch_command(0, i)
            return Int(c.kind) != LATCH_DIVIDER && slug(commandName(c)) == want
        }
    }
}
