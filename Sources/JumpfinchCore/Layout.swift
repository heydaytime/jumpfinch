/// A key press to type: a macOS virtual keycode plus modifiers.
public struct Output: Equatable, Sendable {
    public let keycode: UInt16
    public let mods: Mods
    public init(_ keycode: UInt16, _ mods: Mods = []) {
        self.keycode = keycode
        self.mods = mods
    }
}

/// What a key types alone and with only Shift held. With any other modifiers it types itself.
public struct Binding: Sendable {
    public let plain: Output
    public let shifted: Output?

    public init(plain: Output, shifted: Output?) {
        self.plain = plain
        self.shifted = shifted
    }

    public func resolve(_ held: Mods) -> Output? {
        if held.isEmpty { return plain }
        if held == .shift { return shifted }
        return nil
    }
}

/// How the built-in keyboard types.
public struct Layout: Sendable {
    /// Keys replaced by another key whatever modifiers are held.
    public var remaps: [UInt16: UInt16]
    /// Keys whose output depends on the held modifiers.
    public var bindings: [UInt16: Binding]
    /// Modifier keys that type a key instead when pressed with no other modifier held.
    public var modifierTaps: [UInt16: Output]

    public init(remaps: [UInt16: UInt16], bindings: [UInt16: Binding], modifierTaps: [UInt16: Output]) {
        self.remaps = remaps
        self.bindings = bindings
        self.modifierTaps = modifierTaps
    }
}
