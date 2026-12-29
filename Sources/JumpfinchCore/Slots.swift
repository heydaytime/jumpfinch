import AppKit

/// A pin lasts for the lifetime of its window. Editing the shortcut leaves the pin in place.
struct WindowAssignments<Window: Hashable> {
    private(set) var destinations: [Destination] = []
    private(set) var windows: [UUID: Window] = [:]
    private(set) var current: UUID?
    private(set) var previous: UUID?

    @discardableResult
    mutating func configure(_ destinations: [Destination]) -> Bool {
        let enabled = destinations.filter(\.enabled)
        let oldBundles = Dictionary(uniqueKeysWithValues: self.destinations.map { ($0.id, $0.bundleID) })
        let surviving = Set(enabled.filter { oldBundles[$0.id] == $0.bundleID }.map(\.id))
        self.destinations = enabled
        windows = windows.filter { surviving.contains($0.key) }
        if let current, !surviving.contains(current) { self.current = nil }
        if let previous, !surviving.contains(previous) { self.previous = nil }
        return surviving.count != enabled.count || surviving.count != oldBundles.count
    }

    func owner(of window: Window) -> UUID? {
        windows.first { $0.value == window }?.key
    }

    func focus(of window: Window, in bundleID: String?) -> WindowFocus {
        if let owner = owner(of: window) { return .assigned(owner) }
        if let other = destinations.first(where: { $0.bundleID == bundleID }) {
            return .otherWindow(other.id)
        }
        return .elsewhere
    }

    mutating func remove(where predicate: (Window) -> Bool) {
        windows = windows.filter { !predicate($0.value) }
    }

    mutating func pin(_ window: Window, to id: UUID) {
        if let old = owner(of: window) { windows[old] = nil }
        windows[id] = window
    }

    mutating func visit(_ id: UUID) {
        guard id != current else { return }
        if let current { previous = current }
        else if previous == id { previous = nil }
        current = id
    }

    /// Give an explicit launch request first choice, then follow the user's list order.
    mutating func adopt(_ candidates: [Window], for bundle: String, preferred: UUID? = nil) {
        var seen = Set(windows.values)
        var available = candidates.filter { seen.insert($0).inserted }[...]
        let empty = destinations.filter { $0.bundleID == bundle && windows[$0.id] == nil }
        if let preferred, empty.contains(where: { $0.id == preferred }) {
            windows[preferred] = available.popFirst()
        }
        for destination in empty where destination.id != preferred {
            guard let window = available.popFirst() else { return }
            windows[destination.id] = window
        }
    }

    static func shouldFill(_ destination: Destination, requested: Bool,
                           newWindow: Bool, autoFill: Bool, windowCount: Int) -> Bool {
        destination.fill && (requested || (newWindow && autoFill && windowCount == 1))
    }
}

@MainActor
final class Slots {
    private var assignments = WindowAssignments<AXUIElement>()
    private var autoFill = false
    private var restoreFrames: [AXUIElement: (frame: CGRect, saved: ContinuousClock.Instant)] = [:]
    private var opening: (id: UUID, until: ContinuousClock.Instant)?
    private(set) var bundles: Set<String> = []
    var onFocus: (WindowFocus) -> Void = { _ in }
    var onError: (String) -> Void = { _ in }

    func configure(_ settings: Settings) -> Bool {
        autoFill = settings.autoFill
        guard assignments.configure(settings.destinations) else { return false }
        bundles = Set(assignments.destinations.map(\.bundleID))
        opening = nil
        if bundles.isEmpty { onFocus(.elsewhere) }
        return true
    }

    func suspend() {
        autoFill = false
        opening = nil
        onFocus(.elsewhere)
    }

    var pinnedPIDs: Set<pid_t> { Set(assignments.windows.values.map(\.pid)) }

    func watches(_ app: NSRunningApplication) -> Bool {
        if let bundle = app.bundleIdentifier, bundles.contains(bundle) { return true }
        return assignments.windows.values.contains { $0.pid == app.processIdentifier }
    }

    func terminated(_ pid: pid_t) {
        assignments.remove { $0.pid == pid }
        restoreFrames = restoreFrames.filter { $0.key.pid != pid }
    }

    func go(_ id: UUID) {
        guard let destination = assignments.destinations.first(where: { $0.id == id }) else { return }
        opening = nil
        if let window = assignments.windows[id], window.isAlive {
            activate(window, destination)
            return
        }

        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: destination.bundleID)
        for app in apps {
            discover(app, preferred: id, newWindow: false)
            if let window = assignments.windows[id] {
                activate(window, destination)
                return
            }
        }
        if apps.isEmpty && !destination.launch { return }
        // Reopening an app whose windows are all assigned could focus the wrong destination.
        if apps.contains(where: { app in assignments.windows.values.contains { $0.pid == app.processIdentifier } }) {
            onError("Open another window in \(destination.name) and assign it to this shortcut.")
            return
        }
        guard let url = apps.first?.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: destination.bundleID) else {
            onError("Couldn't find \(destination.name). Select the app again in Shortcuts.")
            return
        }
        opening = (id, .now + .seconds(30))
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] _, error in
            guard let error else { return }
            Task { @MainActor in
                guard let self, self.opening?.id == id else { return }
                self.opening = nil
                self.onError("Couldn't open \(destination.name). \(error.localizedDescription)")
            }
        }
    }

    private func activate(_ window: AXUIElement, _ destination: Destination) {
        guard window.raiseAndFocus() else {
            onError("Couldn't focus \(destination.name). Check that the app is responding and Accessibility is enabled.")
            return
        }
        if destination.fill { fill(window) }
        assignments.visit(destination.id)
        onFocus(.assigned(destination.id))
    }

    func back() {
        if let previous = assignments.previous { go(previous) }
    }

    func bind(_ id: UUID) {
        guard let destination = assignments.destinations.first(where: { $0.id == id }) else { return }
        guard let window = Ax.focusedWindow(), window.pid != getpid(), window.isStandardWindow else {
            onError("Focus a regular app window first, then assign it.")
            return
        }
        opening = nil
        assignments.pin(window, to: id)
        if destination.fill { fill(window) }
        assignments.visit(id)
        onFocus(.assigned(id))
    }

    func toggleFill() {
        guard let window = Ax.focusedWindow(), window.isStandardWindow else { return }
        fill(window, toggle: true)
    }

    private func fill(_ window: AXUIElement, toggle: Bool = false) {
        guard !window.isNativeFullScreen, let frame = window.frame,
              let screen = Geometry.fullScreenFrame(for: frame) else { return }
        if Geometry.isFullScreen(frame, in: screen) {
            guard toggle else { return }
            let old = restoreFrames.removeValue(forKey: window)
            if !window.setFrame(old.flatMap { $0.frame.intersects(screen) ? $0.frame : nil } ?? Geometry.centered(in: screen)) {
                restoreFrames[window] = old
                onError("This window couldn't be restored.")
            }
            return
        }
        // Bound the cache without interrogating every app over Accessibility on each resize.
        guard window.setFrame(screen) else {
            onError("This window couldn't be resized.")
            return
        }
        restoreFrames[window] = (frame, .now)
        if restoreFrames.count > 128, let oldest = restoreFrames.min(by: { $0.value.saved < $1.value.saved }) {
            restoreFrames[oldest.key] = nil
        }
    }

    /// Startup and preference edits adopt existing windows without moving them.
    func discover(_ app: NSRunningApplication, preferred: UUID? = nil, newWindow: Bool) {
        guard let bundle = app.bundleIdentifier, bundles.contains(bundle) else { return }
        let targets = assignments.destinations.filter { $0.bundleID == bundle }
        let pinned = Set(targets.compactMap { assignments.windows[$0.id] })
        assignments.remove { pinned.contains($0) && !$0.isAlive }
        let empty = targets.filter { assignments.windows[$0.id] == nil }
        guard !empty.isEmpty else { return }

        let element = Ax.app(app.processIdentifier)
        let focused = element.element(kAXFocusedWindowAttribute)
        var windows = element.windows
        if let focused {
            windows.removeAll { $0 == focused }
            windows.insert(focused, at: 0)
        }
        windows = windows.filter(\.isStandardWindow)
        let pending = opening.flatMap { $0.until > .now ? $0.id : nil }
        assignments.adopt(windows, for: bundle, preferred: preferred ?? pending)
        for target in empty {
            guard let window = assignments.windows[target.id] else { continue }
            // NSWorkspace owns activation on launch. A slow app must not steal focus back.
            let requested = pending == target.id
            if requested { opening = nil }
            if WindowAssignments<AXUIElement>.shouldFill(target, requested: requested, newWindow: newWindow,
                                                       autoFill: autoFill, windowCount: windows.count) {
                fill(window)
                if newWindow && autoFill { checkRestoredFrame(of: window, for: target.id) }
            }
        }
    }

    /// Some apps restore a saved frame just after the first window-creation notification.
    /// Retry only for the same auto-filled window if that exact frame came back.
    private func checkRestoredFrame(of window: AXUIElement, for id: UUID) {
        guard let original = restoreFrames[window] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, autoFill, assignments.windows[id] == window,
                  assignments.destinations.contains(where: { $0.id == id && $0.fill }),
                  restoreFrames[window]?.saved == original.saved,
                  window.frame == original.frame else { return }
            fill(window)
        }
    }

    func focusChanged() {
        guard let app = NSWorkspace.shared.frontmostApplication, watches(app),
              let window = Ax.app(app.processIdentifier).element(kAXFocusedWindowAttribute) else { return onFocus(.elsewhere) }
        let focus = assignments.focus(of: window, in: app.bundleIdentifier)
        if case .assigned(let id) = focus { assignments.visit(id) }
        onFocus(focus)
    }
}
