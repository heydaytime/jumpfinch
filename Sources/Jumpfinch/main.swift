import AppKit

let app = NSApplication.shared
if let bundleID = Bundle.main.bundleIdentifier,
   let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    .first(where: { $0 != NSRunningApplication.current }) {
    running.activate()
    exit(0)
}
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
