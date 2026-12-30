import CoreGraphics
import Foundation
import JumpfinchCore
import Testing
@testable import Jumpfinch

@Test func builtInGateRequiresPositiveEvidenceForEveryEvent() throws {
    var device: UInt64?
    var lookups: [UInt64] = []
    var gate = KeyboardGate(sender: { _ in device }, isBuiltIn: {
        lookups.append($0)
        return $0 == 17 || $0 == 22
    })
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: Key.a, keyDown: true))
    for (id, permitted) in [(nil, false), (0, false), (17, true), (17, true), (nil, false),
                             (18, false), (18, false), (22, true), (18, false)] as [(UInt64?, Bool)] {
        device = id
        #expect(gate.accepts(event) == permitted)
    }
    #expect(lookups == [17, 18, 22, 18])
}

@Test func unassignedInputRequiresExplicitAllKeyboards() throws {
    var all = try #require(KeyboardGate(scope: .all))
    var builtIn = KeyboardGate(scope: .builtIn)
    for type in [CGEventType.keyDown, .keyUp, .flagsChanged] {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: Key.rightOption, keyDown: true))
        event.type = type
        #expect(builtIn?.accepts(event) != true)
        let accepted = all.accepts(event)
        #expect(accepted)
    }
}

@MainActor @Test func scopeIsLocalAndNeverGrantedByAnOldProfile() throws {
    let name = "KeyboardScopeTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    let folder = FileManager.default.temporaryDirectory.appending(path: name)
    let file = folder.appending(path: "Profile.json")
    defer {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: folder)
    }
    defaults.set(true, forKey: "useKeymaps")
    #expect(AppModel(defaults: defaults, profile: file).keyboardScope == .builtIn)
    defaults.set("invalid", forKey: "keyboardScope")
    let model = AppModel(defaults: defaults, profile: file)
    #expect(model.keyboardScope == .builtIn)
    model.setKeyboardScope(.all)
    #expect(!model.keyboardRequested)
    let reopened = AppModel(defaults: defaults, profile: file)
    #expect(reopened.keyboardScope == .all)
    var imported = Settings()
    imported.mappings = [Mapping(source: Key.a, kind: .replace, output: Chord(keycode: Key.b))]
    reopened.replaceProfile(imported)
    #expect(reopened.error == nil)
    #expect(!reopened.keyboardRequested)
    #expect(reopened.keyboardScope == .builtIn)
    #expect(AppModel(defaults: defaults, profile: file).keyboardScope == .builtIn)
    #expect(try Settings.decode(Data(contentsOf: file)) == imported)
}
