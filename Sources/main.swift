import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var manager: UsageManager!
    private var statusBarController: StatusBarController!

    nonisolated override init() {
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        manager = UsageManager()
        statusBarController = StatusBarController(manager: manager)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController?.handleReopen()
        return true
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.mainMenu = AppMenuBuilder.buildMainMenu()
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
