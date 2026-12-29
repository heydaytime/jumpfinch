import Foundation

public struct Chord: Hashable, Codable, Sendable {
    public let keycode: UInt16
    public let mods: Mods
    public init(keycode: UInt16, mods: Mods = []) {
        self.keycode = keycode
        self.mods = mods
    }

    public var label: String {
        (mods.contains(.control) ? "⌃" : "") + (mods.contains(.option) ? "⌥" : "") +
        (mods.contains(.shift) ? "⇧" : "") + (mods.contains(.command) ? "⌘" : "") +
        KeyNames.label(keycode)
    }

    var output: Output { Output(keycode, mods) }
}

public struct Destination: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var bundleID: String
    public var shortcut: Chord?
    public var pin: Chord?
    public var fill = false
    public var launch = false
    public var enabled = true

    public init(name: String, bundleID: String) {
        self.id = UUID()
        self.name = name
        self.bundleID = bundleID
    }
}

public enum ShortcutAction: Hashable, Sendable {
    case jump(UUID), pin(UUID), back, toggleFill
}

public enum MappingKind: String, Codable, CaseIterable, Sendable {
    case replace, binding, modifierTap
}

public struct Mapping: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var source: UInt16
    public var kind: MappingKind
    public var output: Chord
    public var shifted: Chord?

    public init(source: UInt16, kind: MappingKind, output: Chord, shifted: Chord? = nil) {
        id = UUID()
        self.source = source
        self.kind = kind
        self.output = output
        self.shifted = shifted
    }
}

public struct Settings: Equatable, Codable, Sendable {
    public var destinations: [Destination] = []
    public var back: Chord?
    public var toggleFill: Chord?
    public var autoFill = false
    public var showActive = false
    public var mappings: [Mapping] = []

    public init() {}

    public var bindings: [(Chord, ShortcutAction)] {
        var result: [(Chord, ShortcutAction)] = []
        for item in destinations where item.enabled {
            if let shortcut = item.shortcut { result.append((shortcut, .jump(item.id))) }
            if let pin = item.pin { result.append((pin, .pin(item.id))) }
        }
        if let back { result.append((back, .back)) }
        if let toggleFill { result.append((toggleFill, .toggleFill)) }
        return result
    }

    public var layout: Layout {
        var layout = Layout(remaps: [:], bindings: [:], modifierTaps: [:])
        for item in mappings {
            switch item.kind {
            case .replace: layout.remaps[item.source] = item.output.keycode
            case .binding: layout.bindings[item.source] = Binding(plain: item.output.output, shifted: item.shifted?.output)
            case .modifierTap: layout.modifierTaps[item.source] = item.output.output
            }
        }
        return layout
    }

    public struct Problem: LocalizedError {
        public let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    public func validate() throws {
        var ids = Set<UUID>()
        func check(_ chord: Chord) throws {
            guard KeyNames.codes.contains(chord.keycode), chord.mods.rawValue < 16 else {
                throw Problem("Choose a supported key and modifiers.")
            }
        }
        for item in destinations {
            guard ids.insert(item.id).inserted, !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !item.bundleID.isEmpty, !item.bundleID.contains("/"), item.name.count <= 120,
                  !item.name.contains(where: { $0.isNewline }) else {
                throw Problem("Check the app names and identifiers in this profile.")
            }
            for chord in [item.shortcut, item.pin].compactMap({ $0 }) { try check(chord) }
        }
        var used = Set<Chord>()
        for (chord, _) in bindings {
            try check(chord)
            guard !chord.mods.intersection([.control, .command, .option]).isEmpty,
                  !KeyNames.modifiers.contains(chord.keycode), chord.keycode != Key.capsLock else {
                throw Problem("Include Command, Option or Control and a non-modifier key.")
            }
            guard used.insert(chord).inserted else {
                throw Problem("“\(chord.label)” is already assigned. Choose a different shortcut.")
            }
        }
        var mapped = Set<UInt16>()
        for item in mappings {
            guard ids.insert(item.id).inserted, mapped.insert(item.source).inserted else {
                throw Problem("This key already has a mapping. Edit its existing mapping instead.")
            }
            guard KeyNames.codes.contains(item.source), item.kind == .replace || topRow[item.source] == nil else { throw Problem("Choose a supported source key.") }
            try check(item.output)
            if let shifted = item.shifted { try check(shifted) }
            if item.kind != .binding && item.shifted != nil { throw Problem("Only bindings have a Shift output.") }
            if item.kind == .replace {
                guard item.output.mods.isEmpty, item.source != item.output.keycode else {
                    throw Problem("Choose a different single key for the replacement.")
                }
            } else {
                guard (item.kind == .modifierTap) == KeyNames.modifiers.contains(item.source),
                      !KeyNames.modifiers.contains(item.output.keycode),
                      !(item.shifted.map { KeyNames.modifiers.contains($0.keycode) } ?? false) else {
                    throw Problem("Choose a modifier only as the source of a modifier tap, or use a replacement.")
                }
            }
        }
    }

    private struct Profile: Codable {
        let version: Int
        let settings: Settings
    }

    public func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(Profile(version: 1, settings: self))
    }

    public static func decode(_ data: Data) throws -> Self {
        let profile = try JSONDecoder().decode(Profile.self, from: data)
        guard profile.version == 1 else { throw Problem("Unsupported profile version. Check for a newer Jumpfinch build.") }
        try profile.settings.validate()
        return profile.settings
    }
}
