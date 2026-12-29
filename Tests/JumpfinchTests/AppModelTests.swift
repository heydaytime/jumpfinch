import Foundation
@testable import Jumpfinch
import JumpfinchCore
import Testing

@MainActor @Test func importedShortcutsStayPausedAcrossLaunches() throws {
    let name = "JumpfinchTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    let folder = FileManager.default.temporaryDirectory.appending(path: name)
    let file = folder.appending(path: "Profile.json")
    defer {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: folder)
    }
    let model = AppModel(defaults: defaults, profile: file)
    var imported = Settings()
    imported.back = Chord(keycode: 48, mods: .option)
    model.replaceProfile(imported)
    #expect(model.error == nil)
    #expect(try Settings.decode(Data(contentsOf: file)) == imported)
    let reopened = AppModel(defaults: defaults, profile: file)
    #expect(reopened.paused)
    #expect(!reopened.keyboardRequested)
    reopened.paused = false
    #expect(!AppModel(defaults: defaults, profile: file).paused)
    model.setKeyboard(true)
    #expect(!model.keyboardRequested)
    #expect(model.error != nil)
}

@MainActor @Test func keymapsWaitForAccessibilityAndCancelWithoutSavingConsent() throws {
    let name = "KeymapTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let model = AppModel(defaults: defaults)
    model.settings.mappings = [Mapping(source: Key.a, kind: .replace, output: Chord(keycode: Key.b))]
    var requests = 0
    model.onRequest = { requests += 1 }
    #expect(!model.keyboardRequested)
    model.setKeyboard(true)
    #expect(requests == 1)
    #expect(model.keyboardRequested)
    #expect(!defaults.bool(forKey: "useKeymaps"))
    model.setKeyboard(false)
    #expect(!model.keyboardRequested)
    #expect(!defaults.bool(forKey: "useKeymaps"))
}
