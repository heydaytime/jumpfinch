import Foundation
import JumpfinchCore
import Testing

@Test func firstRunIsInert() throws {
    let settings = Settings()
    try settings.validate()
    #expect(settings.destinations.isEmpty)
    #expect(settings.bindings.isEmpty)
    #expect(settings.mappings.isEmpty)
    #expect(!settings.autoFill)
    #expect(!settings.showActive)
    let item = Destination(name: "Example", bundleID: "org.example.app")
    #expect(!item.launch && !item.fill && item.shortcut == nil && item.pin == nil)
}

struct ProfileTests {
    private let chord = Chord(keycode: Key.a, mods: [.option, .shift])

    @Test func roundTripPreservesChoicesAndActions() throws {
        var settings = Settings()
        var item = Destination(name: "Example", bundleID: "org.example.app")
        item.shortcut = chord
        item.pin = Chord(keycode: Key.a, mods: .command)
        settings.destinations = [item]
        settings.back = Chord(keycode: 48, mods: .option)
        settings.toggleFill = Chord(keycode: Key.returnKey, mods: [.control, .command])
        settings.mappings = [
            Mapping(source: Key.one, kind: .replace, output: Chord(keycode: Key.two)),
            Mapping(source: Key.b, kind: .binding, output: chord, shifted: Chord(keycode: Key.g)),
            Mapping(source: Key.command, kind: .modifierTap, output: chord),
        ]
        let restored = try Settings.decode(settings.encoded())
        #expect(settings == restored)
        #expect(restored.bindings.map { $0.1 } == [.jump(item.id), .pin(item.id), .back, .toggleFill])
        #expect(restored.layout.remaps[Key.one] == Key.two)
        #expect(restored.layout.bindings[Key.b]?.resolve(.shift) == Output(Key.g))
        #expect(restored.layout.modifierTaps[Key.command] == Output(Key.a, [.option, .shift]))
        #expect(chord.label == "⌥⇧A")
    }

    @Test func duplicateShortcutIsRejectedUnlessDisabled() throws {
        var settings = Settings()
        var item = Destination(name: "Example", bundleID: "org.example.app")
        item.pin = chord
        settings.destinations = [item]
        settings.back = chord
        #expect(throws: Settings.Problem.self) { try settings.validate() }
        settings.destinations[0].enabled = false
        try settings.validate()
        #expect(settings.bindings.count == 1)
    }

    @Test func rejectDuplicateIDsAndMappings() {
        var settings = Settings()
        let item = Destination(name: "Example", bundleID: "org.example.app")
        settings.destinations = [item, item]
        #expect(throws: Settings.Problem.self) { try settings.validate() }
        settings.destinations = []
        settings.mappings = [Key.a, Key.g].map {
            Mapping(source: Key.one, kind: .replace, output: Chord(keycode: $0))
        }
        #expect(throws: Settings.Problem.self) { try settings.validate() }
    }

    @Test func rejectUnmodifiedTypingAndInvalidProfiles() throws {
        var settings = Settings()
        for key in [Chord(keycode: 0), Chord(keycode: 2, mods: .shift), Chord(keycode: .max, mods: .control)] {
            settings.back = key
            #expect(throws: Settings.Problem.self) { try settings.validate() }
        }
        let json = try String(decoding: Settings().encoded(), as: UTF8.self)
        let future = json.replacingOccurrences(of: "\"version\" : 1", with: "\"version\" : 99")
        #expect(throws: Settings.Problem.self) { try Settings.decode(Data(future.utf8)) }
        #expect(throws: DecodingError.self) { try Settings.decode(Data("{}".utf8)) }
    }
}
