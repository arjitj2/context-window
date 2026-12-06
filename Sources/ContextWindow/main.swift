import AppKit

let app = NSApplication.shared
// `--demo` runs the panel alone with made-up threads, for recording the demo GIF (docs/releasing.md).
let delegate: NSApplicationDelegate = DemoAppDelegate.isRequested ? DemoAppDelegate() : AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
