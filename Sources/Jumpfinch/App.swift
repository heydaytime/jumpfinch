import AppKit
import SwiftUI
import JumpfinchCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AppModel()
    private lazy var status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var window: NSWindow?
    private var guide: GuidePanel?
    private var refreshTask: Task<Void, Never>?
    private var signalSource: DispatchSourceSignal?
    private var sleeping = false
    private var locked = false
    private var inactive = false

    func applicationDidFinishLaunching(_: Notification) {
        signal(SIGPIPE, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        signalSource = source
        Ax.setGlobalTimeout()
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        status.button?.toolTip = "Jumpfinch"
        model.onChange = { [weak self] in self?.updateStatus() }
        model.onRequest = { [weak self] in self?.requestAccess() }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector: #selector(sessionChanged), name: name, object: nil)
        }
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(sessionChanged),
                                                               name: .init(name), object: nil)
        }
        model.start()
        UpdateChecker.shared.start()
        updateStatus()
        if model.welcome || model.error != nil || !model.loginEnabled { showSettings() }
        watchPermissions()
    }

    private func watchPermissions() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                let showing = self?.guide?.isVisible == true
                do { try await Task.sleep(for: showing ? .milliseconds(450) : .seconds(5)) }
                catch { return }
                guard let self else { return }
                if showing || model.trusted || model.keyboardRequested || window?.isVisible == true {
                    refresh()
                }
            }
        }
    }

    @objc private func sessionChanged(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification: sleeping = true
        case NSWorkspace.didWakeNotification: sleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: inactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: inactive = false
        default: locked = note.name.rawValue == "com.apple.screenIsLocked"
        }
        model.suspend(locked || inactive || sleeping)
    }

    private func refresh() {
        model.refresh()
        if model.trusted && guide?.isVisible == true {
            guide?.orderOut(nil)
            if model.selection == .shortcuts { model.showFirstJump = true }
            showSettings()
        }
    }

    func applicationDidBecomeActive(_: Notification) {
        model.refreshLogin()
        refresh()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }
    func applicationWillTerminate(_: Notification) {
        refreshTask?.cancel()
        model.stop()
    }

    private func updateStatus() {
        guard let button = status.button else { return }
        if model.settings.showActive, let id = model.focusedID,
           let shortcut = model.settings.destinations.first(where: { $0.id == id })?.shortcut {
            button.image = nil
            button.title = KeyNames.label(shortcut.keycode)
        } else {
            button.title = ""
            button.image = NSImage(systemSymbolName: model.paused ? "pause.circle" : "bird.fill",
                                   accessibilityDescription: "Jumpfinch")
        }
    }

    @objc private func showSettings() {
        if window == nil {
            let view = NSHostingView(rootView: SettingsView(model: model).ignoresSafeArea())
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 680),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                 backing: .buffered, defer: false)
            panel.title = "Jumpfinch"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isReleasedWhenClosed = false
            panel.isMovableByWindowBackground = true
            panel.contentView = view
            panel.contentMinSize = NSSize(width: 840, height: 600)
            panel.setFrameAutosaveName("Jumpfinch Settings")
            if !panel.setFrameUsingName("Jumpfinch Settings") { panel.center() }
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    @objc private func requestAccess() {
        if model.trusted { return }
        guide?.orderOut(nil)
        guide = GuidePanel()
        model.openPrivacy("Privacy_Accessibility")
        guide?.orderFrontRegardless()
        watchPermissions()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, key: String = "", id: UUID? = nil) -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.representedObject = id
            return item
        }
        _ = add("Jumpfinch", nil)
        if model.error != nil || !model.shortcutProblems.isEmpty { _ = add("Review an issue…", #selector(showIssues)) }
        if !model.trusted {
            _ = add("Allow window control…", #selector(requestAccess))
        } else if !model.paused {
            let pins = NSMenu()
            for dest in model.settings.destinations where dest.enabled {
                let suffix = dest.shortcut.map { "     " + $0.label } ?? ""
                let item = add(dest.name + suffix, #selector(jump), id: dest.id)
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: dest.bundleID) {
                    let icon = NSWorkspace.shared.icon(forFile: url.path)
                    icon.size = NSSize(width: 16, height: 16)
                    item.image = icon
                }
                item.state = dest.id == model.focusedID ? .on : .off
                let assignment = dest.pin.map { "     " + $0.label } ?? ""
                let pin = pins.addItem(withTitle: dest.name + assignment, action: #selector(pin), keyEquivalent: "")
                pin.target = self
                pin.representedObject = dest.id
            }
            if !pins.items.isEmpty { add("Assign Current Window", nil).submenu = pins }
        }
        menu.addItem(.separator())
        _ = add("Add shortcut…", #selector(addShortcut))
        _ = add(model.paused ? "Resume shortcuts" : "Pause shortcuts", #selector(togglePause))
        if model.keyboardRequested { _ = add("Turn off keymaps", #selector(disableKeyboard)) }
        menu.addItem(.separator())
        _ = add("Settings…", #selector(showSettings), key: ",")
        _ = add("Help", #selector(help))
        _ = add("Quit Jumpfinch", #selector(quit), key: "q")
    }

    @objc private func jump(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { model.jump(id) }
    }
    @objc private func pin(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { model.pin(id) }
    }
    @objc private func togglePause() { model.paused.toggle() }
    @objc private func disableKeyboard() { model.setKeyboard(false) }
    @objc private func showIssues() {
        model.finishWelcome()
        model.selection = .shortcuts
        showSettings()
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func addShortcut() { showSettings(); model.addDestination = true }
    @objc private func help() { model.finishWelcome(); model.selection = .about; showSettings() }
}
