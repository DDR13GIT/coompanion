import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)        // menubar app, no Dock icon
let delegate = AppCoordinator()
app.delegate = delegate
app.run()
