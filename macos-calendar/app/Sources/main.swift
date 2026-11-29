import AppKit

// Menu bar–only app: no Dock icon, no main menu (see also LSUIElement in Info.plist).
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
