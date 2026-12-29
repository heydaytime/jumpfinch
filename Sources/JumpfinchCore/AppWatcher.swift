import AppKit

/// Observe only configured applications, including the owners of temporary cross-app pins.
@MainActor
final class AppWatcher {
    private let slots: Slots
    private var observers: [pid_t: AXObserver] = [:]
    private var retries: [pid_t: Task<Void, Never>] = [:]
    private var workspaceObservers: [NSObjectProtocol] = []

    init(slots: Slots) {
        self.slots = slots
    }

    isolated deinit { stop() }

    func update() {
        guard !slots.bundles.isEmpty else { return stop() }
        if workspaceObservers.isEmpty { subscribe() }
        var apps = Set(slots.bundles.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) })
        for pid in slots.pinnedPIDs {
            if let app = NSRunningApplication(processIdentifier: pid) { apps.insert(app) }
            else { slots.terminated(pid) }
        }
        let desired = Set(apps.map(\.processIdentifier))
        for pid in Set(observers.keys).union(retries.keys).subtracting(desired) { detach(pid) }
        for app in apps {
            if observers[app.processIdentifier] != nil { slots.discover(app, newWindow: false) }
            else { watch(app, newWindow: false) }
        }
        slots.focusChanged()
    }

    private func subscribe() {
        let center = NSWorkspace.shared.notificationCenter
        func on(_ name: Notification.Name, _ body: @escaping @MainActor (AppWatcher, NSRunningApplication) -> Void) {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                MainActor.assumeIsolated { body(self, app) }
            })
        }
        on(NSWorkspace.didLaunchApplicationNotification) { watcher, app in watcher.watch(app, newWindow: true) }
        on(NSWorkspace.didTerminateApplicationNotification) { watcher, app in
            watcher.detach(app.processIdentifier)
            watcher.slots.terminated(app.processIdentifier)
        }
        on(NSWorkspace.didActivateApplicationNotification) { watcher, app in
            watcher.watch(app, newWindow: false)
            watcher.slots.focusChanged()
        }
    }

    func stop() {
        for token in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        workspaceObservers.removeAll()
        for pid in Set(observers.keys).union(retries.keys) { detach(pid) }
    }

    private func detach(_ pid: pid_t) {
        retries.removeValue(forKey: pid)?.cancel()
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }

    private func watch(_ app: NSRunningApplication, newWindow: Bool, attempt: Int = 0) {
        let pid = app.processIdentifier
        guard slots.watches(app), observers[pid] == nil, retries[pid] == nil, !app.isTerminated else { return }
        var observer: AXObserver?
        let result = AXObserverCreate(pid, { _, element, notification, context in
            guard let context else { return }
            let slots = Unmanaged<Slots>.fromOpaque(context).takeUnretainedValue()
            let created = notification as String == kAXWindowCreatedNotification
            let pid = element.pid
            MainActor.assumeIsolated {
                if created, let app = NSRunningApplication(processIdentifier: pid) {
                    slots.discover(app, newWindow: true)
                }
                slots.focusChanged()
            }
        }, &observer)
        guard result == .success, let observer else { return }
        let element = Ax.app(pid)
        let results = [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification].map {
            AXObserverAddNotification(observer, element, $0 as CFString, Unmanaged.passUnretained(slots).toOpaque())
        }
        // A cold launch may precede the app's Accessibility run loop. Retry only transient failures.
        if results.contains(.cannotComplete), attempt < 10 {
            retries[pid] = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(min(3000, 150 << attempt))) }
                catch { return }
                guard let self else { return }
                retries[pid] = nil
                watch(app, newWindow: newWindow, attempt: attempt + 1)
                slots.focusChanged()
            }
            return
        }
        if results.contains(.success) {
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
            observers[pid] = observer
        }
        slots.discover(app, newWindow: newWindow)
    }
}
