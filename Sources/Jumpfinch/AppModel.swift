import AppKit
import JumpfinchCore
import Observation
import ServiceManagement
import UniformTypeIdentifiers

enum SectionID: String, CaseIterable {
    case shortcuts, keyboard, behavior, about
}

@MainActor @Observable
final class AppModel {
    var settings = Settings()
    var selection = SectionID.shortcuts
    var addDestination = false
    var error: String?
    var welcome = true
    var trusted = false
    var paused: Bool {
        didSet {
            if paused != oldValue {
                defaults.set(paused, forKey: "shortcutsPaused")
                updateWindows()
            }
        }
    }
    private let defaults: UserDefaults
    private let profile: URL

    private(set) var keyboardScope: KeyboardScope
    private(set) var keyboardRequested = false
    private var recording = false
    var loginEnabled = false
    var focusedID: UUID?
    var showFirstJump = false
    var shortcutProblems: [String] = []
    var firstJump: Destination? {
        settings.destinations.first { $0.enabled && $0.shortcut != nil }
    }
    var onChange: () -> Void = {}
    var onRequest: () -> Void = {}

    private let engine = WindowEngine()
    private var tap: KeymapTap?
    private var suspended = false
    private var profileUnreadable = false

    init(defaults: UserDefaults = .standard,
         profile: URL = URL.applicationSupportDirectory.appending(path: "Jumpfinch/Profile.json")) {
        self.defaults = defaults
        self.profile = profile
        keyboardScope = KeyboardScope(rawValue: defaults.string(forKey: "keyboardScope") ?? "") ?? .builtIn
        paused = defaults.bool(forKey: "shortcutsPaused")
    }

    func start() {
        engine.onFocus = { [weak self] focus in
            let id = focus.destinationID
            if id != nil && self?.firstJump?.id == id { self?.showFirstJump = false }
            self?.focusedID = id
            self?.onChange()
        }
        engine.onError = { [weak self] message in
            self?.error = message
            self?.onChange()
        }
        refreshLogin()
        welcome = !defaults.bool(forKey: "didWelcome")
        if FileManager.default.fileExists(atPath: profile.path) {
            do { settings = try Settings.decode(Data(contentsOf: profile)) }
            catch {
                profileUnreadable = true
                self.error = "Couldn’t read the saved profile. It’s still on disk. \(error.localizedDescription)"
            }
        }
        keyboardRequested = defaults.bool(forKey: "useKeymaps") && !settings.mappings.isEmpty
        refresh()
    }

    func refresh() {
        let access = Ax.isTrusted(prompt: false)
        if trusted != access {
            trusted = access
            updateWindows()
            if !trusted { setKeyboard(false) }
        }
        if keyboardRequested && tap == nil { connectKeyboard() }
    }

    func suspend(_ value: Bool) {
        guard suspended != value else { return }
        suspended = value
        if value { stopKeyboard() } else { refresh() }
        updateWindows()
    }

    func stop() {
        engine.stop()
        stopKeyboard()
    }

    func finishWelcome() {
        welcome = false
        defaults.set(true, forKey: "didWelcome")
    }

    func requestAccess() { onRequest() }

    @discardableResult
    func save(_ newSettings: Settings) -> Bool {
        do {
            let data = try newSettings.encoded()
            try FileManager.default.createDirectory(at: profile.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            if profileUnreadable {
                try FileManager.default.copyItem(at: profile, to: profile.deletingLastPathComponent()
                    .appending(path: "Recovered-\(UUID()).json"))
                profileUnreadable = false
            }
            try data.write(to: profile, options: .atomic)
            let previous = settings
            settings = newSettings
            if previous.mappings != settings.mappings && keyboardRequested {
                stopKeyboard()
                setKeyboard(!settings.mappings.isEmpty)
            }
            if previous.destinations != settings.destinations || previous.autoFill != settings.autoFill ||
                previous.back != settings.back || previous.toggleFill != settings.toggleFill {
                updateWindows()
            }
            onChange()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    private func updateWindows() {
        if trusted && !paused && !suspended {
            shortcutProblems = engine.apply(settings)
        } else {
            shortcutProblems = []
            engine.stop()
            focusedID = nil
        }
        onChange()
    }

    func jump(_ id: UUID) { engine.perform(.jump(id)) }
    func pin(_ id: UUID) { engine.pin(id) }
    func setRecording(_ active: Bool) {
        recording = active
        if active { stopKeyboard() } else { connectKeyboard() }
        if let issues = engine.setRecording(active) { shortcutProblems = issues }
    }

    func refreshLogin() { loginEnabled = SMAppService.mainApp.status == .enabled }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { self.error = error.localizedDescription }
        refreshLogin()
    }

    func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try Settings.decode(Data(contentsOf: url))
            let confirm = NSAlert()
            confirm.messageText = "Replace your current profile?"
            confirm.informativeText = "This profile contains \(imported.destinations.count) destinations and \(imported.mappings.count) keymaps. Review shortcuts before resuming. Keymaps will be off."
            confirm.addButton(withTitle: "Import and pause")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
            replaceProfile(imported)
        } catch { self.error = error.localizedDescription }
    }

    func replaceProfile(_ imported: Settings) {
        paused = true
        setKeyboard(false)
        setKeyboardScope(.builtIn)
        if save(imported) { selection = .shortcuts }
    }

    func exportProfile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Jumpfinch.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try settings.encoded().write(to: url, options: .atomic) }
        catch { self.error = error.localizedDescription }
    }

    func setKeyboardScope(_ scope: KeyboardScope) {
        guard scope != keyboardScope else { return }
        stopKeyboard()
        keyboardScope = scope
        defaults.set(scope.rawValue, forKey: "keyboardScope")
        connectKeyboard()
    }

    func setKeyboard(_ enabled: Bool) {
        if enabled && settings.mappings.isEmpty { error = "Create a keymap first."; return }
        keyboardRequested = enabled
        if !enabled {
            stopKeyboard()
            defaults.set(false, forKey: "useKeymaps")
        } else if !trusted {
            requestAccess()
        } else {
            connectKeyboard()
            return
        }
        onChange()
    }

    private func connectKeyboard() {
        guard keyboardRequested && trusted && !suspended && !recording && tap == nil else { return }
        guard let gate = KeyboardGate(scope: keyboardScope) else {
            setKeyboard(false)
            error = "This version of macOS can’t identify the built-in keyboard. Keymaps are off."
            return
        }
        tap = KeymapTap(layout: settings.layout, gate: gate) { [weak self] source in
            guard let self, self.tap === source else { return }
            self.setKeyboard(false)
            self.error = "macOS stopped keymaps. Turn them on again when you’re ready."
        }
        if tap == nil {
            keyboardRequested = false
            error = "Couldn’t start keymaps. Check Jumpfinch in Accessibility and try again."
        }
        defaults.set(keyboardRequested, forKey: "useKeymaps")
        onChange()
    }

    private func stopKeyboard() {
        tap?.stop()
        tap = nil
    }

    func openPrivacy(_ pane: String) {
        if !NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!) {
            error = "Open System Settings → Privacy & Security to manage access."
        }
    }
}
