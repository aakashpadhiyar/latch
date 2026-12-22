// Test window for tests/e2e. SIGUSR1 toggles full screen.
import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let w = NSWindow(contentRect: NSRect(x: 200, y: 300, width: 600, height: 400), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
w.title = "LatchVictim"
w.collectionBehavior = [.fullScreenPrimary]
w.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
signal(SIGUSR1, SIG_IGN)
let src = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
src.setEventHandler { w.toggleFullScreen(nil) }
src.resume()
print("ready \(getpid())"); fflush(stdout)
app.run()
