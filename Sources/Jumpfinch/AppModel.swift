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
    let helperBundled: Bool
    var awaitingApproval = false
    private let defaults: UserDefaults
    private let profile: URL

    var keyboardActive = false
    var keyboardRequested = false
    var keyboardStatus = "Off"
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
    private let helper = SMAppService.daemon(plistName: "dev.heydaytime.jumpfinch-keyboardd.plist")
    private var agent: KeyboardAgent?
    private var revision = 0
    private var suspended = false
    private var profileUnreadable = false

    init(defaults: UserDefaults = .standard,
         profile: URL = URL.applicationSupportDirectory.appending(path: "Jumpfinch/Profile.json"),
         helperBundled: Bool = Bundle.main.url(forAuxiliaryExecutable: "jumpfinch-keyboardd") != nil) {
        self.defaults = defaults
        self.profile = profile
        self.helperBundled = helperBundled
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
        refresh()
    }

    func refresh() {
        let access = Ax.isTrusted(prompt: false)
        if trusted != access {
            trusted = access
            updateWindows()
            if !trusted { setKeyboard(false) }
        }
        if keyboardRequested && agent == nil && !suspended { connectKeyboard() }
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
            if previous.mappings != settings.mappings && keyboardRequested { setKeyboard(false) }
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

    func setKeyboard(_ enabled: Bool) {
        if !enabled {
            keyboardRequested = false
            stopKeyboard()
            return
        }
        guard helperBundled else { error = "This build includes the editor only."; return }
        guard !settings.mappings.isEmpty else { error = "Create a keymap first."; return }
        guard trusted else { requestAccess(); return }
        guard Bundle.main.bundleURL.deletingLastPathComponent().path == "/Applications" else {
            error = "Move the signed app to Applications and reopen it before enabling the helper."
            return
        }
        let warning = NSAlert()
        warning.messageText = "Enable experimental keymaps for this session?"
        warning.informativeText = "The helper takes control of your built-in MacBook keyboard, including in password fields. It needs administrator approval and Input Monitoring. It uses US key positions. Quit Jumpfinch to restore normal typing. Editing maps also turns them off."
        warning.addButton(withTitle: "Cancel")
        warning.addButton(withTitle: "Enable keymaps")
        guard warning.runModal() == .alertSecondButtonReturn else { return }
        do {
            if helper.status == .notRegistered { try helper.register() }
            keyboardRequested = true
            connectKeyboard()
            if helper.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { self.error = error.localizedDescription }
    }

    private func connectKeyboard() {
        guard keyboardRequested && trusted && !suspended && agent == nil else { return }
        let state = helper.status
        awaitingApproval = state == .requiresApproval
        guard state == .enabled else {
            keyboardStatus = awaitingApproval ? "Approve in Login Items" : "Helper unavailable"
            return
        }
        keyboardStatus = "Connecting to helper…"
        let token = revision
        let keyboard = KeyboardAgent(agentIdentifier: "dev.heydaytime.jumpfinch", layout: settings.layout) { [weak self] state in
            guard let self, self.revision == token else { return }
            switch state {
            case .accessLost:
                self.setKeyboard(false)
                self.refresh()
                self.error = "Accessibility changed. Keymaps have been turned off."
                return
            case .connected, .waiting:
                self.keyboardActive = state == .connected
                self.keyboardStatus = self.keyboardActive ? "On" : "Check Input Monitoring and built-in keyboard"
            }
            self.onChange()
        }
        agent = keyboard
        keyboard.start()
    }

    private func stopKeyboard() {
        revision += 1
        agent?.stop()
        agent = nil
        awaitingApproval = false
        keyboardActive = false
        keyboardStatus = keyboardRequested ? "Paused" : "Off"
        onChange()
    }

    func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

    func openInputMonitoring() { openPrivacy("Privacy_ListenEvent") }

    func openPrivacy(_ pane: String) {
        if !NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!) {
            error = "Open System Settings → Privacy & Security to manage access."
        }
    }

    func removeHelper() {
        setKeyboard(false)
        do {
            if helper.status != .notRegistered { try helper.unregister() }
        } catch { self.error = error.localizedDescription }
    }
}
